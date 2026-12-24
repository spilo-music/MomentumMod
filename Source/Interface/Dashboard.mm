#import "Bindings.hpp"
#include <initializer_list>
#import "Overlay.hpp"
#import "Dashboard.hpp"
#import "Lobby.hpp"

namespace
{
NSColor *Ink(int rgb, CGFloat alpha = 1)
{
    return [NSColor colorWithSRGBRed:(rgb>>16)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:alpha];
}

NSColor *Light() { return Ink(0xf4f8fc); }
NSColor *Mute() { return Ink(0xa6bac8); }
NSColor *Accent() { return Ink(0x56e6d0); }
NSColor *Panel() { return Ink(0x101c28,.94); }
NSUserDefaults *Prefs() { return NSUserDefaults.standardUserDefaults; }

void Box(CGFloat x, CGFloat y, CGFloat w, CGFloat h, NSColor *color, CGFloat radius = 3)
{
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,w,h) xRadius:radius yRadius:radius] fill];
}

void Text(NSString *value, CGFloat x, CGFloat y, CGFloat size, NSColor *color, CGFloat width = 900,
          NSFontWeight weight = NSFontWeightMedium, NSTextAlignment align = NSTextAlignmentLeft)
{
    if (!value.length) return;
    auto style = [NSMutableParagraphStyle new];
    style.alignment = align;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    auto font = [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
    [value drawInRect:NSMakeRect(x,y,width,size*1.6) withAttributes:@{NSFontAttributeName:font,
        NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:style}];
}

NSString *Time(double seconds)
{
    if (seconds <= 0) return @"—";
    long ms = lround(seconds*1000);
    return [NSString stringWithFormat:@"%02ld:%02ld.%03ld",ms/60000,(ms/1000)%60,ms%1000];
}

void Shape(int rgb, std::initializer_list<NSPoint> points)
{
    auto path = [NSBezierPath bezierPath];
    auto p = points.begin();
    [path moveToPoint:*p++];
    while (p != points.end()) [path lineToPoint:*p++];
    [path closePath];
    [Ink(rgb) setFill];
    [path fill];
}

void Runner()
{
    Shape(0x152536,{{732,357},{770,385},{721,478},{610,509},{584,497},{676,440}});
    Shape(0x30475a,{{676,440},{721,478},{610,509}});
    Shape(0x65efda,{{676,440},{644,460},{696,393}});
    Shape(0x101e2c,{{603,491},{616,513},{576,568},{572,525}});
    Shape(0x142533,{{792,292},{896,242},{950,198},{958,221},{910,289},{812,334}});
    Shape(0x4c667b,{{855,279},{910,289},{958,221}});
    Shape(0x62e7d2,{{905,254},{943,215},{921,254}});
    Shape(0xc9d9e3,{{756,294},{822,298},{784,394},{704,377}});
    Shape(0x52667c,{{822,298},{784,394},{739,352}});
    Shape(0x263e52,{{704,377},{739,352},{784,394},{766,429},{695,403}});
    Shape(0x132331,{{695,403},{784,394},{878,455},{853,494},{767,450}});
    Shape(0x43596b,{{784,394},{878,455},{823,454}});
    Shape(0x243b51,{{878,455},{845,584},{811,589},{826,484}});
    Shape(0x8199a8,{{878,455},{845,584},{847,500}});
    Shape(0x5af2d6,{{826,484},{837,494},{816,561}});
    Shape(0x132331,{{811,583},{845,578},{893,606},{807,606}});
    Shape(0x6cebd6,{{807,606},{893,606},{873,612},{809,612}});
    Shape(0x1b2b3c,{{776,301},{796,246},{841,261},{816,318}});
    Shape(0xe5eff6,{{789,252},{800,217},{844,205},{874,230},{866,271},{838,293},{809,284}});
    Shape(0x668294,{{789,252},{827,248},{838,293},{809,284}});
    Shape(0x142735,{{827,248},{874,230},{866,271},{838,293}});
    Shape(0x50f7d8,{{830,256},{872,241},{867,254},{841,265}});
    Shape(0xf3fafb,{{794,300},{752,279},{684,296},{669,318},{740,327},{769,341}});
    Shape(0x678094,{{669,318},{753,304},{769,341},{737,351}});
    Shape(0x25394c,{{684,296},{669,318},{623,400},{607,383},{640,311}});
    Shape(0x77f4dd,{{684,296},{640,311},{629,332}});
    Shape(0x132331,{{607,383},{623,400},{604,431},{586,413}});
    Shape(0x5cf2d5,{{726,366},{786,383},{780,392},{719,374}});
}
}

@implementation Dashboard
{
    NSMutableDictionary<NSString *,NSValue *> *targets;
    NSMutableDictionary<NSString *,NSImage *> *images;
    NSString *hover, *query, *draft, *section;
    BOOL favorites, editing, browsing, hosting;
    Lobby *lobby;
    NSInteger offset, binding;
    NSString *drag, *parent, *returnPage;
    double epoch, nextUpdate;
}

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]))
    {
        epoch = CACurrentMediaTime();
        section = @"Game";
        images = [NSMutableDictionary dictionary];
        lobby = [Lobby new];
        lobby.alias = [NSString stringWithFormat:@"Runner %04d",arc4random_uniform(10000)];
        lobby.status = @"Offline";
        __weak Dashboard *weak = self;
        lobby.changed = ^{ weak.needsDisplay = YES; };
        query = draft = @"";
        [Prefs() registerDefaults:@{@"Sensitivity":@100,@"Rate":@120,@"Fov":@90,@"HudSize":@100,
                                     @"HudKeys":@YES,@"HudDot":@YES,@"HudSpeed":@YES,@"HudTimer":@YES}];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (CGFloat)scale { return MIN(self.bounds.size.width/1280,self.bounds.size.height/720); }
- (NSPoint)origin
{
    return NSMakePoint((self.bounds.size.width-1280*self.scale)/2,(self.bounds.size.height-720*self.scale)/2);
}

- (void)show:(NSString *)page
{
    if ([page isEqual:@"Customize"] || [page isEqual:@"Lobby"]) parent = _page;
    if ([page isEqual:@"Board"]) returnPage = _page;
    lobby.map = _current;
    binding = 0;
    self.page = page;
    self.hidden = !page;
    self.notice = nil;
    editing = NO;
    hover = nil;
    offset = 0;
    targets = nil;
    if (page)
    {
        [self.window makeFirstResponder:self];
        self.window.acceptsMouseMovedEvents = YES;
        self.needsDisplay = YES;
    }
}

- (void)refresh
{
    double now = CACurrentMediaTime();
    if (now >= nextUpdate && ([_page isEqual:@"Home"] || [_page isEqual:@"Loading"]))
    {
        self.needsDisplay = YES;
        nextUpdate = now + 1./30;
    }
}

- (NSImage *)image:(NSString *)map
{
    if (!images[map])
    {
        NSString *file = [NSBundle.mainBundle pathForResource:map ofType:@"png"];
        if (file) images[map] = [[NSImage alloc] initWithContentsOfFile:file];
    }
    return images[map];
}

- (void)preview:(NSString *)map rect:(NSRect)rect
{
    NSImage *photo = [self image:map];
    if (!photo) return;
    CGFloat scale = MAX(rect.size.width/photo.size.width,rect.size.height/photo.size.height);
    NSRect crop = NSMakeRect(0,0,rect.size.width/scale,rect.size.height/scale);
    crop.origin.x = (photo.size.width-crop.size.width)/2;
    crop.origin.y = (photo.size.height-crop.size.height)/2;
    [photo drawInRect:rect fromRect:crop operation:NSCompositingOperationSourceOver
                       fraction:1 respectFlipped:YES hints:nil];
}

- (void)button:(NSString *)action title:(NSString *)title x:(CGFloat)x y:(CGFloat)y w:(CGFloat)w h:(CGFloat)h active:(BOOL)active
{
    targets[action] = [NSValue valueWithRect:NSMakeRect(x,y,w,h)];
    BOOL over = [hover isEqual:action];
    Box(x,y,w,h,active ? Accent() : over ? Ink(0x386473) : Ink(0x233444,.96));
    Text(title,x+6,y+(h-20)/2,16,active ? Ink(0x0b2530) : Light(),w-12,NSFontWeightSemibold,NSTextAlignmentCenter);
}

- (void)home
{
    double t = CACurrentMediaTime()-epoch;
    [NSGraphicsContext saveGraphicsState];
    auto shift = [NSAffineTransform transform];
    [shift translateXBy:12*sin(.45*t) yBy:4*cos(.7*t)];
    [shift concat];
    if (!_playing) Runner();
    [NSGraphicsContext restoreGraphicsState];
    Text(_playing ? @"PAUSED" : @"MOMENTUM",66,124,59,Light(),470,NSFontWeightBlack);
    Text(@"M  O  D     /     M A C   E D I T I O N",71,198,15,Accent());
    NSArray *rows = _playing ? @[@"Resume",@"Maps",@"Settings",@"Lobby",@"Home"] :
                               @[@"Maps",@"Settings",@"Lobby",@"Quit"];
    for (NSInteger i=0; i<NSInteger(rows.count); ++i)
    {
        NSString *key = rows[i];
        NSString *title = [key isEqual:@"Maps"] ? @"Play" : [key isEqual:@"Home"] ? @"Main menu" : key;
        CGFloat y = 273+i*61;
        BOOL focus = [hover isEqual:key] || (!hover && !i);
        targets[key] = [NSValue valueWithRect:NSMakeRect(70,y,346,54)];
        Box(70,y,346,54,focus ? Ink(0x40d8c6,.25) : Ink(0x0e1c29,.74));
        if (focus) Box(70,y,4,54,Accent());
        NSDictionary *icons = @{@"Maps":@"play.fill",@"Settings":@"gearshape.fill",@"Lobby":@"person.2.fill",
                                @"Quit":@"power",@"Resume":@"play.fill",@"Home":@"house.fill"};
        auto icon = [NSImage imageWithSystemSymbolName:icons[key] accessibilityDescription:nil];
        if (@available(macOS 12.0, *))
        {
            auto tint = [NSImageSymbolConfiguration configurationWithPaletteColors:@[focus ? Accent() : Light()]];
            icon = [icon imageWithSymbolConfiguration:tint];
        }
        [icon drawInRect:NSMakeRect(93,y+16,22,22) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                fraction:1 respectFlipped:YES hints:nil];
        Text(title,135,y+10,25,focus ? Accent() : Light(),236,NSFontWeightBold);
        Text(@"›",382,y+6,30,focus ? Accent() : Mute());
    }
    Box(966,132,260,116,Panel());
    Text(@"LOCAL PROFILE",986,150,13,Accent());
    Text(@"Runner",986,174,25,Light(),210,NSFontWeightBold);
    Text([NSString stringWithFormat:@"%lu installed maps",_maps.count],986,211,15,Mute());
    Box(966,264,260,236,Panel());
    [self preview:_map rect:NSMakeRect(966,264,260,135)];
    Text(@"IN YOUR LIBRARY",985,416,12,Accent());
    Text(_map,985,442,22,Light(),224,NSFontWeightBold);
    targets[@"Library"] = [NSValue valueWithRect:NSMakeRect(966,264,260,236)];
    Text(_playing ? @"ESC    Resume      /      M    Map selector" : @"PORT UPDATE     /     Textured maps, practice saves and instant replay",70,650,15,Mute());
}

- (NSString *)recordKey
{
    return [NSString stringWithFormat:@"Runs.%@.%d.%ld",_map,[_profile isEqual:@"Surf"],(long)_track];
}

- (void)records:(CGFloat)x y:(CGFloat)y width:(CGFloat)w rows:(NSInteger)rows
{
    NSArray *runs = [Prefs() arrayForKey:self.recordKey];
    Text(@"LOCAL LEADERBOARD",x,y,15,Accent());
    Text(@"RANK             PLAYER",x,y+37,12,Mute());
    Text(@"TIME",x+w-115,y+37,12,Mute());
    if (!runs.count) Text(@"No ranked runs on this track yet.",x,y+83,16,Mute());
    for (NSInteger i=0;i<rows && i+offset<NSInteger(runs.count);++i)
    {
        NSDictionary *run = runs[i+offset];
        CGFloat top = y+62+i*36;
        Box(x,top,w,33,Ink(0x24394a,.76));
        Text(@(i+offset+1).stringValue,x+12,top+7,15,Accent());
        Text(@"Runner",x+84,top+7,15,Light());
        Text(Time([run[@"Time"] doubleValue]),x+w-115,top+7,15,Light());
    }
    if (offset > 0) [self button:@"Prev" title:@"‹" x:x+w-78 y:y-7 w:34 h:30 active:NO];
    if (offset+rows < NSInteger(runs.count)) [self button:@"Next" title:@"›" x:x+w-36 y:y-7 w:34 h:30 active:NO];
}

- (void)filters:(CGFloat)x y:(CGFloat)y
{
    [self button:@"Bhop" title:@"Bhop" x:x y:y w:100 h:38 active:[_profile isEqual:@"Bhop"]];
    [self button:@"Surf" title:@"Surf" x:x+106 y:y w:100 h:38 active:[_profile isEqual:@"Surf"]];
    [self button:@"Track" title:[NSString stringWithFormat:@"Track %ld  ›",(long)_track] x:x+220 y:y w:130 h:38 active:NO];
}

- (void)mapsPage
{
    Box(54,116,476,544,Panel());
    [self button:@"Search" title:query.length ? query : editing ? @"Type a name…" : @"⌕    Search maps" x:72 y:134 w:296 h:42 active:editing];
    [self button:@"Favorites" title:@"★  Favorites" x:376 y:134 w:136 h:42 active:favorites];
    NSInteger i = 0;
    for (NSString *name in _maps)
    {
        NSString *key = [@"Star." stringByAppendingString:name];
        BOOL star = [Prefs() boolForKey:key];
        if ((favorites && !star) || (query.length && ![name localizedCaseInsensitiveContainsString:query])) continue;
        CGFloat y = 195+i++*116;
        NSString *action = [@"Map." stringByAppendingString:name];
        targets[action] = [NSValue valueWithRect:NSMakeRect(72,y,382,106)];
        BOOL on = [name isEqual:_map];
        Box(72,y,440,106,on ? Ink(0x24535e) : [hover isEqual:action] ? Ink(0x334b5b) : Ink(0x1d2c3b));
        [self preview:name rect:NSMakeRect(72,y,160,106)];
        if (on) Box(72,y,4,106,Accent());
        Text(name,248,y+22,21,Light(),204,NSFontWeightBold);
        Text([name isEqual:@"TriggerTests"] ? @"Movement   /   Practice" : @"Graphics   /   Sandbox",248,y+59,14,Mute());
        [self button:key title:star ? @"★" : @"☆" x:462 y:y+32 w:38 h:40 active:star];
    }
    Text(i ? [NSString stringWithFormat:@"%ld maps   /   Installed",(long)i] : @"No maps match these filters",74,613,15,Mute());
    Box(548,116,678,544,Panel());
    [self preview:_map rect:NSMakeRect(548,116,678,194)];
    Box(548,247,678,63,Ink(0x07121d,.77));
    Text(_map,572,258,32,Light(),600,NSFontWeightBold);
    [self filters:572 y:327];
    [self records:572 y:391 width:630 rows:3];
    [self button:@"Start" title:@"▶    PLAY MAP" x:966 y:585 w:236 h:54 active:YES];
    Text(@"Local   /   Unrated",572,602,16,Mute());
}

- (void)loading
{
    Text(@"LOADING MAP",76,486,16,Accent());
    Text(_map,72,510,52,Light(),960,NSFontWeightBold);
    Box(76,605,1128,5,Ink(0x304555));
    Box(76+884*fmod(CACurrentMediaTime(),1.),605,244,5,Accent());
    Text(_profile,76,632,17,Light());
    Text(@"Preparing geometry and textures…",872,632,16,Mute());
}

- (void)settings
{
    Box(54,116,1172,544,Panel());
    NSInteger i = 0;
    for (NSString *tab in @[@"Game",@"Video",@"Controls",@"HUD"])
        [self button:tab title:tab x:78 y:146+60*i++ w:228 h:50 active:[section isEqual:tab]];
    Text(section,352,146,30,Light(),700,NSFontWeightBold);
    if ([section isEqual:@"Controls"])
    {
        NSArray *names = @[@"Forward",@"Left",@"Back",@"Right",@"Jump",@"Crouch"];
        for (NSInteger j=0;j<6;++j)
        {
            CGFloat x=350+410*(j%2), y=205+58*(j/2);
            Text(names[j],x,y+10,18,Light());
            [self button:[NSString stringWithFormat:@"Bind%ld",long(j)] title:binding==j+1 ? @"Press key…" : KeyTitle(AssignedKeys()[j])
                       x:x+192 y:y w:170 h:44 active:binding==j+1];
        }
        [self button:@"RestoreKeys" title:@"Restore controls" x:350 y:390 w:224 h:42 active:NO];
        Text(@"K   Save      L   Restore      [   ]   Cycle saves      P   Replay",352,456,16,Light());
        Text(@"R   Retry      V   Fly      B   Mode      M   Maps      H   HUD",352,491,16,Light());
        Text(@"Tab   Rankings      Shift + Tab   Previous view      N   Next view",352,526,16,Light());
        Text(@"1–5   Practice starts      0   Spawn      Esc   Pause",352,561,16,Light());
        return;
    }
    if ([section isEqual:@"HUD"])
    {
        [self button:@"Customize" title:@"Open HUD editor" x:352 y:228 w:268 h:52 active:YES];
        Text(@"Drag components on the map or adjust the size and accent color.",352,306,17,Mute());
        return;
    }
    NSArray *rows = [section isEqual:@"Video"] ? @[@"Rate",@"Fov",@"Fullscreen"] : @[@"Sensitivity",@"Invert"];
    NSDictionary *names = @{@"Rate":@"Frame rate limit",@"Fov":@"Field of view",@"Fullscreen":@"Fullscreen",
                             @"Sensitivity":@"Mouse sensitivity (%)",@"Invert":@"Invert vertical look"};
    for (NSInteger j=0;j<NSInteger(rows.count);++j)
    {
        NSString *key = rows[j];
        CGFloat y = 216+j*78;
        Box(350,y,832,66,Ink(0x1d2d3f));
        Text(names[key],376,y+20,18,Light());
        if ([key isEqual:@"Fullscreen"] || [key isEqual:@"Invert"])
        {
            BOOL on = [key isEqual:@"Fullscreen"] ? (self.window.styleMask & NSWindowStyleMaskFullScreen)!=0 : [Prefs() boolForKey:key];
            [self button:key title:on ? @"On" : @"Off" x:968 y:y+12 w:188 h:42 active:on];
        }
        else
        {
            [self button:[key stringByAppendingString:@"-"] title:@"−" x:968 y:y+12 w:42 h:42 active:NO];
            Text([Prefs() stringForKey:key],1010,y+20,19,Light(),104,NSFontWeightBold,NSTextAlignmentCenter);
            [self button:[key stringByAppendingString:@"+"] title:@"+" x:1114 y:y+12 w:42 h:42 active:NO];
        }
    }
    Text(@"Changes are saved automatically on this Mac.",352,582,16,Mute());
}

- (void)board
{
    Box(132,114,1016,544,Panel());
    Text(_map,162,140,30,Light(),480,NSFontWeightBold);
    [self filters:162 y:197];
    [self records:162 y:265 width:606 rows:8];
    Box(800,136,322,494,Ink(0x1b2b39));
    Text(@"PLAYERS",820,159,15,Accent());
    Text(@"Runner   ·   You",820,202,18,Light());
    NSInteger i=0;
    for (NSString *member in lobby.members) Text(member,820,239+i++*32,15,Mute(),275);
    [self button:@"Lobby" title:@"Lobby" x:820 y:508 w:280 h:44 active:NO];
    [self button:@"Customize" title:@"Customize HUD" x:820 y:564 w:280 h:44 active:YES];
}

- (void)finish
{
    Box(180,120,920,522,Panel());
    double elapsed = [_result[@"Time"] doubleValue], best = [_result[@"Best"] doubleValue];
    Text(_map,214,150,24,Light());
    Text(Time(elapsed),210,192,60,Accent(),474,NSFontWeightBold);
    Text([_result[@"Practice"] boolValue] ? @"Practice run" : !best || elapsed<best ? @"New personal best" : @"Run complete",218,274,18,Light());
    Text(@"PREVIOUS BEST",770,174,14,Mute());
    Text(Time(best),770,204,30,Light());
    if (best) Text([NSString stringWithFormat:@"%+.3f s",elapsed-best],770,256,20,elapsed<best ? Accent() : Ink(0xff9989));
    NSArray *splits = _result[@"Splits"];
    Text(@"STAGE TIMES    /    SECONDS",218,332,14,Mute());
    NSInteger n = MIN(8,NSInteger(splits.count));
    double peak = MAX(.001,[[splits valueForKeyPath:@"@max.self"] doubleValue]);
    for (NSInteger i=0;i<n;++i)
    {
        double seconds = [splits[i] doubleValue];
        CGFloat y = 494-100*seconds/peak, width = 814./n;
        Box(218+i*width,y,width-14,495-y,Ink(0x338c91));
        Text([NSString stringWithFormat:@"%.3f",seconds],220+i*width,y-24,15,Light());
        Text([NSString stringWithFormat:@"Stage %ld",long(i+1)],220+i*width,508,14,Mute());
    }
    [self button:@"Retry" title:@"Retry" x:216 y:565 w:180 h:48 active:YES];
    [self button:@"Replay" title:@"Watch replay" x:408 y:565 w:180 h:48 active:NO];
    [self button:@"Board" title:@"Leaderboard" x:600 y:565 w:202 h:48 active:NO];
    [self button:@"Resume" title:@"Continue" x:814 y:565 w:248 h:48 active:NO];
}

- (void)customize
{
    Box(24,100,255,490,Panel());
    NSInteger i=0;
    for (NSString *key in @[@"HudSpeed",@"HudTimer",@"HudKeys",@"HudDot"])
    {
        NSString *title = @[@"Speed",@"Timer",@"Input keys",@"Crosshair"][i];
        [self button:key title:title x:42 y:124+i++*48 w:220 h:40 active:[Prefs() boolForKey:key]];
    }
    [self button:@"HudSize-" title:@"−" x:42 y:328 w:44 h:40 active:NO];
    Text([NSString stringWithFormat:@"%@%%",[Prefs() stringForKey:@"HudSize"]],88,337,17,Light(),124,NSFontWeightBold,NSTextAlignmentCenter);
    [self button:@"HudSize+" title:@"+" x:218 y:328 w:44 h:40 active:NO];
    [self button:@"Color" title:@"Accent color" x:42 y:384 w:220 h:42 active:NO];
    [self button:@"Font" title:@"Toggle typeface" x:42 y:433 w:220 h:42 active:NO];
    [self button:@"Defaults" title:@"Reset HUD" x:42 y:482 w:220 h:42 active:NO];
    Text(@"Drag HUD items to move",48,547,15,Mute());
}

- (void)lobbyPage
{
    Box(676,98,550,577,Panel());
    Text(@"LOCAL NETWORK",700,119,14,Accent());
    Text(lobby.status,700,145,19,Light(),494);
    if (!hosting && !browsing)
    {
        Text(@"Find players on the same Wi-Fi or Ethernet network.",700,202,16,Mute(),500);
        Text(@"Chat and see which map each player is running.",700,231,16,Mute(),500);
        [self button:@"Host" title:@"Create room" x:700 y:300 w:240 h:50 active:YES];
        [self button:@"Browse" title:@"Find rooms" x:950 y:300 w:250 h:50 active:NO];
        return;
    }
    [self button:@"Leave" title:@"Leave" x:1096 y:117 w:104 h:38 active:NO];
    NSInteger i=0;
    if (browsing && !lobby.members.count)
    {
        for (NSString *room in lobby.rooms)
        {
            if (i>=8) break;
            [self button:[NSString stringWithFormat:@"Join%ld",long(i)] title:room x:700 y:187+i*52 w:496 h:44 active:NO];
            ++i;
        }
        return;
    }
    Text(lobby.alias,700,186,16,Accent());
    for (NSString *name in lobby.members) Text(name,700,212+23*i++,15,Light(),484);
    if (lobby.invitation)
    {
        Text(lobby.invitation,700,380,15,Light());
        [self button:@"Accept" title:@"Accept" x:968 y:374 w:106 h:36 active:YES];
        [self button:@"Decline" title:@"Decline" x:1082 y:374 w:110 h:36 active:NO];
    }
    i=0;
    for (NSString *message in lobby.messages) Text(message,700,428+i++*25,15,Light(),490);
    [self button:@"Chat" title:draft.length ? draft : @"Type a message…" x:700 y:608 w:384 h:44 active:editing];
    [self button:@"Send" title:@"Send" x:1092 y:608 w:104 h:44 active:YES];
}

- (void)drawRect:(NSRect)rect
{
    [NSGraphicsContext saveGraphicsState];
    auto transform = [NSAffineTransform transform];
    [transform translateXBy:self.origin.x yBy:self.origin.y];
    [transform scaleBy:self.scale];
    [transform concat];
    targets = [NSMutableDictionary dictionary];
    BOOL home = [_page isEqual:@"Home"], loading = [_page isEqual:@"Loading"];
    BOOL edit = [_page isEqual:@"Customize"];
    if (home || loading || (!_playing && !edit))
    {
        CGFloat pan = home ? 22*sin((CACurrentMediaTime()-epoch)*.19) : 0;
        [self preview:loading ? _map : _maps.lastObject rect:NSMakeRect(-82+pan,-46,1444,812)];
    }
    [Ink(0x06121f,edit ? .12 : home ? .52 : .73) setFill];
    NSRectFillUsingOperation(NSMakeRect(-5000,-5000,10000,10000),NSCompositingOperationSourceOver);
    if (home || [_page isEqual:@"Pause"])
    {
        auto fade = [[NSGradient alloc] initWithStartingColor:Ink(0x061421,.96) endingColor:Ink(0x061421,0)];
        [fade drawInRect:NSMakeRect(-1000,-500,1880,1700) angle:0];
        [self home];
    }
    else if (loading) [self loading];
    else if (edit)
    {
        [self button:@"Back" title:@"‹   Done editing" x:24 y:38 w:255 h:48 active:YES];
        [self customize];
    }
    else
    {
        Box(0,0,1280,82,Panel(),0);
        [self button:@"Back" title:@"‹   Back" x:54 y:19 w:107 h:44 active:NO];
        NSDictionary *titles = @{@"Maps":@"Map selector",@"Settings":@"Settings",@"Board":@"Leaderboard",
                                 @"Finish":@"Run summary",@"Customize":@"HUD editor",@"Lobby":@"Lobby"};
        Text(titles[_page],186,20,30,Light(),540,NSFontWeightBold);
        Text(@"M O M E N T U M",997,29,17,Accent(),222,NSFontWeightHeavy,NSTextAlignmentRight);
        if ([_page isEqual:@"Maps"]) [self mapsPage];
        if ([_page isEqual:@"Settings"]) [self settings];
        if ([_page isEqual:@"Board"]) [self board];
        if ([_page isEqual:@"Finish"]) [self finish];

        if ([_page isEqual:@"Lobby"]) [self lobbyPage];
    }
    Text(_notice,56,683,16,Accent());
    [NSGraphicsContext restoreGraphicsState];
}

- (NSString *)targetAt:(NSEvent *)event
{
    auto point = [self convertPoint:event.locationInWindow fromView:nil];
    point.x = (point.x-self.origin.x)/self.scale;
    point.y = (point.y-self.origin.y)/self.scale;
    for (NSString *key in targets)
        if (NSPointInRect(point,targets[key].rectValue)) return key;
    return nil;
}

- (void)mouseMoved:(NSEvent *)event
{
    NSString *key = [self targetAt:event];
    if (key == hover || [key isEqual:hover]) return;
    hover = key;
    self.needsDisplay = YES;
}

- (void)mouseDown:(NSEvent *)event
{
    NSString *key = [self targetAt:event];
    drag = nil;
    if (key) [self perform:key];
    else if ([_page isEqual:@"Customize"]) drag = [_hud componentAt:event.locationInWindow];
}

- (void)mouseDragged:(NSEvent *)event
{
    if (drag && [_page isEqual:@"Customize"]) [_hud move:drag to:event.locationInWindow];
}

- (void)perform:(NSString *)key
{
    self.needsDisplay = YES;
    editing = NO;
    if ([key isEqual:@"Back"])
    {
        if ([_page isEqual:@"Loading"] || [_page isEqual:@"Home"]) return;
        if ([_page isEqual:@"Customize"] || [_page isEqual:@"Lobby"]) return [self show:parent];
        if ([_page isEqual:@"Board"] && [returnPage isEqual:@"Finish"]) return [self show:@"Finish"];
        if ([_page isEqual:@"Pause"] || [_page isEqual:@"Board"] || [_page isEqual:@"Finish"]) return _command(@"Resume");
        return [self show:_playing ? @"Pause" : @"Home"];
    }
    binding = 0;
    self.notice = nil;
    if ([key hasPrefix:@"Bind"]) { binding = [key substringFromIndex:4].integerValue+1; return; }
    if ([key isEqual:@"RestoreKeys"]) { [Prefs() removeObjectForKey:@"MovementKeys"]; return; }
    if ([key isEqual:@"Library"]) key = @"Maps";
    if ([key isEqual:@"Search"] || [key isEqual:@"Chat"]) { editing = YES; return; }
    if ([key isEqual:@"Favorites"]) { favorites = !favorites; return; }
    if ([key hasPrefix:@"Map."]) { self.map = [key substringFromIndex:4]; _track=0; offset=0; return; }
    if ([key isEqual:@"Bhop"] || [key isEqual:@"Surf"]) { self.profile=key; offset=0; return; }
    if ([key isEqual:@"Track"])
    {
        if ([_map isEqual:@"TriggerTests"]) _track=(_track+1)%3;
        else self.notice = @"This test map has no timed tracks.";
        offset=0;
        return;
    }
    if ([key isEqual:@"Next"]) { offset++; return; }
    if ([key isEqual:@"Prev"]) { offset=MAX(0,offset-1); return; }
    if ([@[@"Game",@"Video",@"Controls",@"HUD"] containsObject:key]) { section=key; return; }
    if ([key hasSuffix:@"+"] || [key hasSuffix:@"-"])
    {
        NSString *name = [key substringToIndex:key.length-1];
        BOOL rate = [name isEqual:@"Rate"], size = [name isEqual:@"HudSize"], fov = [name isEqual:@"Fov"];
        NSInteger value = [Prefs() integerForKey:name]+([key hasSuffix:@"+"] ? 1 : -1)*(rate?30:5);
        [Prefs() setInteger:MAX(rate?30:size?60:fov?60:5,MIN(rate?240:size?160:fov?115:300,value)) forKey:name];
        _command(@"Apply");
    }
    else if ([key isEqual:@"Color"]) [Prefs() setInteger:([Prefs() integerForKey:key]+1)%4 forKey:key];
    else if ([key isEqual:@"Defaults"]) [_hud resetLayout];
    else if ([key hasPrefix:@"Star."] || [key hasPrefix:@"Hud"] || [key isEqual:@"Font"] || [key isEqual:@"Invert"])
        [Prefs() setBool:![Prefs() boolForKey:key] forKey:key];
    else if ([key isEqual:@"Host"] || [key isEqual:@"Browse"])
    {
        hosting = [key isEqual:@"Host"];
        browsing = !hosting;
        [lobby start:hosting];
    }
    else if ([key isEqual:@"Leave"]) { [lobby leave]; hosting=browsing=NO; }
    else if ([key hasPrefix:@"Join"]) [lobby join:[key substringFromIndex:4].integerValue];
    else if ([key isEqual:@"Accept"] || [key isEqual:@"Decline"]) [lobby answer:[key isEqual:@"Accept"]];
    else if ([key isEqual:@"Send"]) { if (draft.length) [lobby send:draft]; draft=@""; editing=YES; }
    else if ([@[@"Lobby",@"Settings",@"Customize",@"Board"] containsObject:key]) [self show:key];
    else _command(key);
    _hud.needsDisplay = YES;
}

- (void)keyDown:(NSEvent *)event { [self handle:event]; }

- (void)handle:(NSEvent *)event
{
    if ([_page isEqual:@"Loading"]) return;
    if (binding)
    {
        NSNumber *key = @(event.keyCode);
        if (KeyTitle(key))
        {
            NSMutableArray *values = [AssignedKeys() mutableCopy];
            NSUInteger other = [values indexOfObject:key];
            if (other != NSNotFound) values[other] = values[binding-1];
            values[binding-1] = key;
            [Prefs() setObject:values forKey:@"MovementKeys"];
            self.notice = nil;
        }
        else if (event.keyCode!=53) self.notice = @"Reserved key. Choose a movement key, arrow, F, G, Z, X, Y, T, U, I, O or J.";
        binding = 0;
        self.needsDisplay = YES;
        return;
    }
    if (event.keyCode==53)
    {
        if (editing) { editing=NO; self.needsDisplay=YES; return; }
        return [self perform:@"Back"];
    }
    if (editing)
    {
        BOOL chat = [_page isEqual:@"Lobby"];
        NSString *value = chat ? draft : query;
        if (event.keyCode==36) { if (chat) [self perform:@"Send"]; else editing=NO; }
        else if (event.keyCode==51 && value.length)
            value = [value substringToIndex:[value rangeOfComposedCharacterSequenceAtIndex:value.length-1].location];
        else if (value.length < 120 && event.characters.length &&
                 [event.characters rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound)
            value = [value stringByAppendingString:event.characters];
        if (event.keyCode!=36) { if (chat) draft=value; else query=value; }
        self.needsDisplay=YES;
        return;
    }
    if (event.keyCode==48 && [_page isEqual:@"Board"]) [self perform:@"Back"];
    if (event.keyCode==46 && [_page isEqual:@"Maps"]) [self perform:@"Back"];
    else if (event.keyCode==46 || (event.keyCode==36 && [_page isEqual:@"Home"])) _command(@"Maps");
    else if (event.keyCode==36 && [_page isEqual:@"Maps"]) _command(@"Start");
}
@end
