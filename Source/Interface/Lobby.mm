#import "Lobby.hpp"
#import <MultipeerConnectivity/MultipeerConnectivity.h>

@interface Lobby () <MCSessionDelegate,MCNearbyServiceAdvertiserDelegate,MCNearbyServiceBrowserDelegate>
@end

@implementation Lobby
{
    MCSession *session;
    MCNearbyServiceBrowser *browser;
    MCNearbyServiceAdvertiser *advertiser;
    NSMutableArray<MCPeerID *> *peers;
    NSMutableDictionary<MCPeerID *,NSString *> *maps;
    void (^respond)(BOOL,MCSession *);
}

- (void)update
{
    self.rooms = [peers valueForKey:@"displayName"];
    auto list = [NSMutableArray array];
    for (MCPeerID *peer in session.connectedPeers)
        [list addObject:[NSString stringWithFormat:@"%@   /   %@",peer.displayName,maps[peer] ?: @"Joining"]];
    self.members = list;
    if (_changed) _changed();
}

- (void)answer:(BOOL)accept
{
    if (respond) respond(accept,accept ? session : nil);
    respond = nil;
    self.invitation = nil;
    [self update];
}

- (void)leave
{
    [self answer:NO];
    [advertiser stopAdvertisingPeer];
    [browser stopBrowsingForPeers];
    [session disconnect];
    advertiser = nil;
    browser = nil;
    session = nil;
    peers = nil;
    maps = nil;
    self.messages = @[];
    self.status = @"Offline";
    [self update];
}

- (void)start:(BOOL)host
{
    [self leave];
    auto identity = [[MCPeerID alloc] initWithDisplayName:_alias];
    session = [[MCSession alloc] initWithPeer:identity securityIdentity:nil encryptionPreference:MCEncryptionRequired];
    session.delegate = self;
    peers = [NSMutableArray array];
    maps = [NSMutableDictionary dictionary];
    if (host)
    {
        advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:identity discoveryInfo:nil serviceType:@"mom-local"];
        advertiser.delegate = self;
        [advertiser startAdvertisingPeer];
        self.status = @"Hosting a room";
    }
    else
    {
        browser = [[MCNearbyServiceBrowser alloc] initWithPeer:identity serviceType:@"mom-local"];
        browser.delegate = self;
        [browser startBrowsingForPeers];
        self.status = @"Searching for rooms…";
    }
    [self update];
}

- (void)join:(NSInteger)index
{
    if (index<0 || index>=NSInteger(peers.count)) return;
    [browser invitePeer:peers[index] toSession:session withContext:nil timeout:25];
    self.status = @"Waiting for approval…";
    [self update];
}

- (void)browser:(MCNearbyServiceBrowser *)source foundPeer:(MCPeerID *)peer withDiscoveryInfo:(NSDictionary *)info
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source != self->browser || [self->peers containsObject:peer]) return;
        [self->peers addObject:peer];
        [self update];
    });
}

- (void)browser:(MCNearbyServiceBrowser *)source lostPeer:(MCPeerID *)peer
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source != self->browser) return;
        [self->peers removeObject:peer];
        [self update];
    });
}

- (void)advertiser:(MCNearbyServiceAdvertiser *)source didReceiveInvitationFromPeer:(MCPeerID *)peer
       withContext:(NSData *)context invitationHandler:(void (^)(BOOL,MCSession *))handler
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source != self->advertiser || self->respond || self->session.connectedPeers.count>=7)
        {
            handler(NO,nil);
            return;
        }
        self->respond = [handler copy];
        self.invitation = [peer.displayName stringByAppendingString:@" wants to join"];
        [self update];
    });
}

- (void)advertiser:(MCNearbyServiceAdvertiser *)source didNotStartAdvertisingPeer:(NSError *)error
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source==self->advertiser) { self.status = error.localizedDescription; [self update]; }
    });
}

- (void)browser:(MCNearbyServiceBrowser *)source didNotStartBrowsingForPeers:(NSError *)error
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source==self->browser) { self.status = error.localizedDescription; [self update]; }
    });
}

- (BOOL)broadcast:(NSString *)message
{
    NSArray *recipients = session.connectedPeers;
    if (!recipients.count) return NO;
    NSError *error = nil;
    BOOL sent = [session sendData:[message dataUsingEncoding:NSUTF8StringEncoding] toPeers:recipients
                             withMode:MCSessionSendDataReliable error:&error];
    if (!sent) self.status = error.localizedDescription;
    return sent;
}

- (void)setMap:(NSString *)value
{
    if ([_map isEqual:value]) return;
    _map = [value copy];
    if (_map) [self broadcast:[@"M" stringByAppendingString:_map]];
}

- (void)append:(NSString *)message
{
    NSMutableArray *array = [_messages mutableCopy];
    if (array.count>=7) [array removeObjectAtIndex:0];
    [array addObject:message];
    self.messages = array;
    [self update];
}

- (void)send:(NSString *)text
{
    if ([self broadcast:[@"C" stringByAppendingString:text]]) [self append:[@"You   " stringByAppendingString:text]];
    else [self append:@"Message not sent. Check the room connection."];
}

- (void)session:(MCSession *)source peer:(MCPeerID *)peer didChangeState:(MCSessionState)state
{
    dispatch_async(dispatch_get_main_queue(),^{
        if (source != self->session) return;
        if (state==MCSessionStateConnected && self.map) [self broadcast:[@"M" stringByAppendingString:self.map]];
        if (state==MCSessionStateNotConnected) [self->maps removeObjectForKey:peer];
        self.status = self->advertiser ? @"Hosting a room" : source.connectedPeers.count ? @"Connected" :
                      state==MCSessionStateConnecting ? @"Connecting…" : @"Select a room";
        [self update];
    });
}

- (void)session:(MCSession *)source didReceiveData:(NSData *)data fromPeer:(MCPeerID *)peer
{
    if (data.length>512) return;
    auto payload = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (payload.length<2 || [payload rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound) return;
    dispatch_async(dispatch_get_main_queue(),^{
        if (source!=self->session || ![source.connectedPeers containsObject:peer]) return;
        NSString *text = [payload substringFromIndex:1];
        if ([payload hasPrefix:@"M"]) self->maps[peer] = text;
        if ([payload hasPrefix:@"C"]) [self append:[NSString stringWithFormat:@"%@   %@",peer.displayName,text]];
        [self update];
    });
}

- (void)session:(MCSession *)s didReceiveStream:(NSInputStream *)stream withName:(NSString *)name fromPeer:(MCPeerID *)peer
{
    [stream close];
}

- (void)session:(MCSession *)s didStartReceivingResourceWithName:(NSString *)name fromPeer:(MCPeerID *)peer withProgress:(NSProgress *)progress
{
    [progress cancel];
}

- (void)session:(MCSession *)s didFinishReceivingResourceWithName:(NSString *)name fromPeer:(MCPeerID *)peer atURL:(NSURL *)url withError:(NSError *)error {}
@end
