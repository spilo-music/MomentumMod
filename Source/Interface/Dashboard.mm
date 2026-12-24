#import "../Platform/MapLibrary.hpp"
#import "../Panorama/Runtime.hpp"
#import "Navigation.hpp"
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
NSColor *Accent() { return Ink(Navigation::Color(@"light-blue")); }
NSColor *Panel() { return Ink(0x06080b,.81); }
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
    PanelRuntime *panels;
    NSInteger offset, binding, sortIndex, mapPage;
    BOOL collapsed, detailed, completed;
    NSString *drag, *parent, *returnPage, *settingsQuery, *roomQuery;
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
        panels = [PanelRuntime new];
        lobby.alias = [NSString stringWithFormat:@"Runner %04d",arc4random_uniform(10000)];
        lobby.status = @"Offline";
        __weak Dashboard *weak = self;
        lobby.changed = ^{ weak.needsDisplay = YES; };
        query = draft = settingsQuery = roomQuery = @"";
        [Prefs() registerDefaults:@{@"Sensitivity":@100,@"Rate":@120,@"Fov":@90,@"HudSize":@100,
                                     @"HudKeys":@YES,@"HudDot":@YES,@"HudSpeed":@YES,@"HudTimer":@YES}];
    }
    return self;
}

- (void)setHud:(Overlay *)overlay
{
    _hud = overlay;
    overlay.replayCommands = panels.navigation[@"replay"];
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
    if ([@[@"Lobby",@"Profile",@"QuitPrompt",@"Customize"] containsObject:page ?: @""] &&
        ![@[@"Lobby",@"Profile",@"QuitPrompt",@"Customize"] containsObject:_page ?: @""]) parent = _page;
    detailed = NO;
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
        NSString *file = MapResource(map,@"png");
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
    Box(x,y,w,h,active ? Accent() : over ? Ink(0x246e94) : Ink(0xffffff,.12));
    Text(title,x+6,y+(h-20)/2,16,active ? Ink(0x0b2530) : Light(),w-12,NSFontWeightSemibold,NSTextAlignmentCenter);
}

- (void)nav:(NSString *)action icon:(NSString *)symbol x:(CGFloat)x y:(CGFloat)y width:(CGFloat)w text:(NSString *)title
{
    BOOL active = [action isEqual:_page] || ([action isEqual:@"Root"] && [_page isEqual:@"Home"]);
    BOOL over = [hover isEqual:action];
    BOOL rail = w<50;
    CGFloat height = rail ? 48 : Navigation::Dimension(@"topnav-height");
    targets[action] = [NSValue valueWithRect:NSMakeRect(x,y,w,height)];
    if (active || over)
    {
        Box(x,y,w,height,Ink(0xffffff,active ? .16 : .09),0);
        if (!rail) Box(x,y+height-3,w,3,Accent(),0);
    }
    auto color = active || over ? Accent() : Light();
    Navigation::Icon(symbol,x+(rail ? w/2 : 27),y+height/2,rail ? 21 : 25,color);
    if (title) Navigation::Heading(title,x+49,y+12,21,w-50,color);
}

- (void)navigation
{
    CGFloat bar=Navigation::Dimension(@"topnav-height");
    CGFloat rail=Navigation::Dimension(@"rightnav-width");
    Box(0,0,1280,bar,Ink(0x040608,.76),0);
    Box(1280-rail,bar,rail,720-bar,Ink(0x040608,.72),0);
    [self nav:@"Root" icon:@"forward.fill" x:0 y:0 width:203 text:@"Momentum"];
    CGFloat x=203;
    NSDictionary *icons=@{@"Maps":@"play.circle",@"Learn":@"book.fill",@"Settings":@"gearshape.fill",
                          @"Lobby":@"person.2.fill",@"Updates":@"newspaper.fill"};
    NSArray *top=panels.navigation[@"top"] ?: @[@{@"action":@"Maps"},@{@"action":@"Learn"},@{@"action":@"Settings"}];
    for (NSDictionary *item in top)
    {
        NSString *action=item[@"action"];
        CGFloat size=[item[@"size"] doubleValue] ?: bar;
        targets[action]=[NSValue valueWithRect:NSMakeRect(x,0,size,bar)];
        BOOL selected=[_page isEqual:action] || [hover isEqual:action];
        if (selected)
        {
            Box(x,0,size,bar,Ink(0xffffff,.18),0);
            Box(x,bar-3,size,3,Accent(),0);
        }
        Navigation::Icon(icons[action],x+size/2,bar/2,size-2*([item[@"padding"] doubleValue] ?: 12),selected ? Accent() : Light());
        x+=size;
    }
    NSDictionary *labels=@{@"Maps":@"Play",@"Learn":@"Learn",@"Settings":@"Settings"};
    Navigation::Heading(labels[hover ?: @""] ?: labels[_page] ?: @"",x+19,12,22,360,Light());
    if (_playing) [self nav:@"Resume" icon:@"arrow.uturn.left" x:877 y:0 width:132 text:@"Resume"];
    [self nav:@"Profile" icon:@"person.crop.circle" x:1010 y:0 width:155 text:@"Runner"];
    [self nav:@"QuitPrompt" icon:@"power" x:1226 y:0 width:54 text:nil];
    CGFloat y=bar+11;
    NSArray *side=panels.navigation[@"side"] ?: @[@{@"action":@"Lobby"},@{@"action":@"Updates"}];
    for (NSDictionary *item in side)
    {
        NSString *action=item[@"action"];
        CGFloat height=[item[@"size"] doubleValue] ?: rail;
        BOOL over=[hover isEqual:action] || [_page isEqual:action];
        targets[action]=[NSValue valueWithRect:NSMakeRect(1280-rail,y,rail,height)];
        if (over) Box(1280-rail,y,rail,height,Ink(0xffffff,.16),0);
        Navigation::Icon(icons[action],1280-rail/2,y+height/2,height-2*([item[@"padding"] doubleValue] ?: 3),over ? Accent() : Light());
        y+=height;
    }
    if (lobby.invitation) Box(1266,72,9,9,Accent(),5);
    NSString *tip = @{@"Lobby":@"Nearby lobby",@"Account":@"Local profile",@"Updates":@"What’s new",
                      @"QuitPrompt":_playing ? @"Leave map" : @"Quit game"}[hover ?: @""];
    if (tip && targets[hover])
    {
        auto r = targets[hover].rectValue;
        CGFloat y = MAX(56,NSMidY(r)-17);
        Box(1070,y,166,35,Ink(0x000000,.92));
        Text(tip,1078,y+8,15,Light(),150,NSFontWeightSemibold,NSTextAlignmentCenter);
    }
}

- (void)home
{
    if (_playing)
    {
        Navigation::Heading(_current,54,510,48,900,Light());
        Text(@"Paused    /    Escape to resume",57,581,19,Accent());
        [self button:@"Board" title:@"Leaderboard" x:57 y:630 w:206 h:46 active:NO];
        return;
    }
    [NSGraphicsContext saveGraphicsState];
    auto shift = [NSAffineTransform transform];
    [shift translateXBy:89 yBy:4*cos((CACurrentMediaTime()-epoch)*.7)];
    [shift concat];
    Runner();
    [NSGraphicsContext restoreGraphicsState];
    Box(35,119,570,collapsed ? 56 : 468,Ink(0x040609,.78));
    Navigation::Heading(@"Latest news",53,131,25,428,Light());
    [self button:@"Minimize" title:collapsed ? @"+" : @"−" x:549 y:134 w:36 h:30 active:NO];
    if (!collapsed)
    {
        [self preview:_maps.count > 2 ? _maps[2] : _maps.firstObject rect:NSMakeRect(53,181,534,196)];
        Navigation::Fade(NSMakeRect(53,260,534,117),Ink(0,0),Ink(0,.92),90);
        Navigation::Heading(@"Native map collection",68,321,32,494,Light());
        Text(@"LOCAL UPDATE",55,398,13,Accent());
        Text(@"Explore your installed maps,",55,426,17,Light(),525);
        Text(@"save practice locations and replay your last 90 seconds.",55,451,17,Light(),525);
        [self button:@"Library" title:@"Browse maps   ›" x:55 y:507 w:190 h:49 active:YES];
        [self button:@"Guide" title:@"Movement guide" x:256 y:507 w:190 h:49 active:NO];
    }
    Box(0,664,1244,56,Ink(0x000000,.64),0);
    Navigation::Icon(@"desktopcomputer",38,691,24,Accent());
    Text(@"Mac edition     /     Local profile",64,681,16,Light());
    Text([NSString stringWithFormat:@"%lu installed maps",_maps.count],977,681,16,Mute(),231,NSFontWeightMedium,NSTextAlignmentRight);
}

- (void)guide
{
    Box(48,108,1154,542,Panel());
    Navigation::Heading(@"Learn movement",77,133,35,700,Light());
    NSArray *rows = @[@[@"Bunny hop",@"Build speed, hold Space and air-strafe with A or D."],
                      @[@"Surf",@"Hold D to launch. Steer into the ramp and release W."],
                      @[@"Water",@"Look down and move forward to dive. Jump to surface."],
                      @[@"Ladder",@"Walk toward the ladder. Jump to push away."]];
    for (NSInteger i=0;i<4;i++)
    {
        CGFloat y=211+i*92;
        Box(76,y,1096,80,Ink(0xffffff,.07));
        Navigation::Heading(rows[i][0],96,y+21,24,193,Accent());
        Text(rows[i][1],288,y+28,17,Light(),684);
        [self button:[NSString stringWithFormat:@"Lesson%ld",long(i+1)] title:@"Practice   ›" x:981 y:y+17 w:172 h:46 active:NO];
    }
    Text(@"Lessons open TriggerTests using the default key names. Check Settings for custom controls.",80,601,15,Mute());
}

- (void)profilePage
{
    CGFloat drawer = Navigation::Dimension(@"drawer-width");
    Box(1280-Navigation::Dimension(@"rightnav-width")-drawer,56,drawer,664,Panel(),0);
    Navigation::Heading(@"Local profile",759,91,29,400,Light());
    Navigation::Icon(@"person.crop.circle",807,205,98,Accent());
    Text(@"Runner",882,171,29,Light());
    Text(@"On this Mac",882,216,16,Mute());
    Navigation::Heading(@"Map history",761,294,23,413,Light());
    NSInteger i = 0;
    NSArray *recent = [_maps sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b){
        return [@([Prefs() doubleForKey:[@"Played." stringByAppendingString:b]])
            compare:@([Prefs() doubleForKey:[@"Played." stringByAppendingString:a]])];
    }];
    for (NSString *name in recent)
    {
        if (i == 3) break;
        CGFloat y=351+86*i++;
        [self preview:name rect:NSMakeRect(760,y,120,68)];
        Text(name,899,y+8,18,Light());
        Text([NSString stringWithFormat:@"%ld launches",long([Prefs() integerForKey:[@"Count." stringByAppendingString:name]])],899,y+38,15,Mute());
    }
    [self button:@"Back" title:@"Close" x:762 y:633 w:452 h:44 active:NO];
}

- (NSString *)recordKey
{
    return [NSString stringWithFormat:@"Runs.%@.%d.%ld",_map,[_profile isEqual:@"Surf"],(long)_track];
}

- (void)records:(CGFloat)x y:(CGFloat)y width:(CGFloat)w rows:(NSInteger)rows
{
    NSArray *runs = [Prefs() arrayForKey:self.recordKey];
    Navigation::Heading(@"Local times",x,y-6,21,260,Light());
    Text([NSString stringWithFormat:@"%ld / %ld",long(offset/rows+1),long(MAX(1,(NSInteger(runs.count)+rows-1)/rows))],x+w-175,y,14,Mute(),83,NSFontWeightMedium,NSTextAlignmentRight);
    Text(@"FROM BEST",x+w-262,y+37,12,Mute());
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
        double delta = [run[@"Time"] doubleValue]-[runs[0][@"Time"] doubleValue];
        Text(delta ? [NSString stringWithFormat:@"+%.3f",delta] : @"PB",x+w-262,top+7,15,delta ? Mute() : Accent());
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
    Box(21,77,537,604,Panel());
    Navigation::Heading(@"Maps",40,91,26,135,Light());
    [self button:@"Bhop" title:@"Bhop" x:295 y:91 w:116 h:39 active:[_profile isEqual:@"Bhop"]];
    [self button:@"Surf" title:@"Surf" x:418 y:91 w:120 h:39 active:[_profile isEqual:@"Surf"]];
    [self button:@"Search" title:query.length ? query : editing ? @"Type a name…" : @"Search maps" x:40 y:148 w:310 h:39 active:editing];
    [self button:@"Clear" title:@"×" x:354 y:148 w:38 h:39 active:NO];
    [self button:@"Favorites" title:@"★  Favorites" x:398 y:148 w:140 h:39 active:favorites];
    NSArray *orders = @[@"Installed",@"Name A–Z",@"Last played",@"Local popularity"];
    [self button:@"Sort" title:[orders[sortIndex] stringByAppendingString:@"   ↓"] x:40 y:197 w:247 h:38 active:NO];
    [self button:@"Completed" title:@"Completed" x:295 y:197 w:243 h:38 active:completed];
    NSArray *ordered = _maps;
    if (sortIndex)
        ordered = [_maps sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
            if (self->sortIndex!=1)
            {
                NSString *prefix = self->sortIndex==2 ? @"Played." : @"Count.";
                double first = [Prefs() doubleForKey:[prefix stringByAppendingString:a]];
                double second = [Prefs() doubleForKey:[prefix stringByAppendingString:b]];
                if (first!=second) return first>second ? NSOrderedAscending : NSOrderedDescending;
            }
            return [a localizedStandardCompare:b];
        }];
    NSInteger i=0;
    NSString *search = [query stringByReplacingOccurrencesOfString:@"_" withString:@""];
    for (NSString *name in ordered)
    {
        NSString *key = [@"Star." stringByAppendingString:name];
        BOOL star = [Prefs() boolForKey:key];
        BOOL done = NO;
        for (int track=0;track<3;track++)
            done |= [Prefs() doubleForKey:[NSString stringWithFormat:@"Best.%@.%d.%d",name,[_profile isEqual:@"Surf"],track]]>0;
        if ((completed && !done) || (favorites && !star) || (search.length && ![name localizedCaseInsensitiveContainsString:search])) continue;
        NSInteger row = i++;
        if (row/3 != mapPage) continue;
        CGFloat y = 251+(row%3)*116;
        NSString *action = [@"Map." stringByAppendingString:name];
        targets[action] = [NSValue valueWithRect:NSMakeRect(40,y,438,107)];
        BOOL on = [name isEqual:_map];
        Box(40,y,498,107,on ? Ink(Navigation::Color(@"blue"),.42) : Ink(0xffffff,[hover isEqual:action] ? .21 : .08));
        [self preview:name rect:NSMakeRect(40,y,173,107)];
        if (on) Box(40,y,4,107,Accent());
        Text(name,233,y+18,17,Light(),241,NSFontWeightBold);
        Text([name isEqual:@"TriggerTests"] ? @"Movement   /   Practice" : [name hasPrefix:@"Surf"] ? @"Surf" : [name hasPrefix:@"Bhop"] ? @"Bhop" : @"Sandbox",233,y+50,14,Mute());
        Text(done ? @"✓  Completed" : @"Installed",233,y+75,13,done ? Accent() : Mute());
        [self button:key title:star ? @"★" : @"☆" x:484 y:y+32 w:40 h:40 active:star];
    }
    if (mapPage) [self button:@"PreviousMaps" title:@"‹  Prev" x:315 y:611 w:104 h:41 active:NO];
    if (i > (mapPage+1)*3) [self button:@"NextMaps" title:@"Next  ›" x:432 y:611 w:106 h:41 active:NO];
    Text(i ? [NSString stringWithFormat:@"%ld of %lu installed",long(i),_maps.count] : @"No maps match these filters",42,624,16,Mute());
    Box(572,77,650,604,Panel());
    [self preview:_map rect:NSMakeRect(572,77,650,215)];
    Navigation::Fade(NSMakeRect(572,172,650,120),Ink(0,0),Ink(0,.92),90);
    Navigation::Heading(_map,591,228,36,480,Light());
    [self button:@"Gallery" title:@"Gallery" x:1092 y:236 w:111 h:40 active:NO];
    [self button:@"Track" title:[NSString stringWithFormat:@"Track %ld   ›",long(_track)] x:592 y:308 w:165 h:40 active:NO];
    Text([_profile stringByAppendingString:@"    /    Standard"],783,317,17,Mute());
    [self records:592 y:379 width:610 rows:4];
    [self button:@"Start" title:@"▶    PLAY MAP" x:969 y:608 w:233 h:51 active:YES];
    Text(@"Local   /   Unrated",593,625,16,Mute());
}

- (void)gallery
{
    [self preview:_map rect:NSMakeRect(100,91,1040,524)];
    Box(100,530,1040,85,Ink(0,.82));
    Navigation::Heading(_map,120,541,23,500,Light());
    NSString *description = @{@"TriggerTests":@"Teleporters, ramps, water, ladders and timed tracks.",
                               @"ShaderTest":@"Material and model comparison course.",
                               @"CubemapTest":@"Indoor lighting and surface test."}[_map];
    Text(description ?: @"Imported local map",120,580,16,Light());
    [self button:@"CloseGallery" title:@"Return to maps" x:934 y:550 w:185 h:43 active:NO];
}

- (void)loading
{
    Navigation::Fade(NSMakeRect(0,0,1280,212),Ink(0,.87),Ink(0,0),90);
    Navigation::Fade(NSMakeRect(0,504,1280,216),Ink(0,0),Ink(0,.95),90);
    NSDictionary *elements = [panels loading:_map mode:_profile uploading:_uploading];
    if (elements[@"MapName"] && elements[@"ProgressBar"])
    {
        for (NSDictionary *panel in elements.allValues)
        {
            NSDictionary *style=panel[@"style"];
            CGFloat x=[panel[@"x"] doubleValue]/1.5, y=[panel[@"y"] doubleValue]/1.5;
            CGFloat width=[panel[@"w"] doubleValue]/1.5, height=[panel[@"h"] doubleValue]/1.5;
            if ([panel[@"type"] isEqual:@"ProgressBar"])
            {
                Box(x,y,width,height,Ink(0x333333),0);
                Box(x,y,width*(_uploading ? .75 : .25),height,Ink(Navigation::Color(@"blue")),0);
            }
            if (![panel[@"type"] isEqual:@"Label"]) continue;
            CGFloat size=[style[@"font-size"] doubleValue]/1.5;
            NSString *text=panel[@"text"];
            if ([style[@"text-transform"] isEqual:@"uppercase"]) text=text.uppercaseString;
            BOOL right=[style[@"text-align"] isEqual:@"right"] || [style[@"horizontal-align"] isEqual:@"right"];
            BOOL center=[style[@"horizontal-align"] isEqual:@"center"];
            if (!right && !center) Navigation::Heading(text,x,y,size,width,Light());
            else Text(text,x,y,size,Light(),width,right ? NSFontWeightBold : NSFontWeightMedium,
                      right ? NSTextAlignmentRight : NSTextAlignmentCenter);
        }
        return;
    }
    Navigation::Heading(_map,32,20,46,850,Light());
    Text(@"Momentum Mod    /    Local maps",35,88,21,Light());
    Text(_profile.uppercaseString,922,31,34,Light(),324,NSFontWeightHeavy,NSTextAlignmentRight);
    Text([_map isEqual:@"TriggerTests"] ? @"Practice   •   3 tracks" : @"Sandbox   •   Unrated",861,86,20,Light(),385,NSFontWeightMedium,NSTextAlignmentRight);
    Text(@"K saves your position. Press L to return to it.",0,604,17,Light(),1280,NSFontWeightMedium,NSTextAlignmentCenter);
    Text(_uploading ? @"Preparing Metal buffers" : @"Reading map geometry and textures",31,664,18,Light());
    Text(_uploading ? @"2 / 2" : @"1 / 2",1095,664,18,Light(),150,NSFontWeightBold,NSTextAlignmentRight);
    Box(0,706,1280,14,Ink(0x333333),0);
    Box(0,706,_uploading ? 960 : 320,14,Ink(Navigation::Color(@"blue")),0);
    Box(250*fmod(CACurrentMediaTime(),1.),706,70,14,Accent(),0);
}

- (void)settings
{
    Box(21,77,287,600,Panel());
    Box(319,77,903,600,Panel());
    [self button:@"FindSetting" title:settingsQuery.length ? settingsQuery : editing ? @"Type a setting…" : @"Search settings" x:38 y:97 w:213 h:40 active:editing];
    [self button:@"ClearSetting" title:@"×" x:255 y:97 w:38 h:40 active:NO];
    NSInteger i = 0;
    NSDictionary *namesByTab = @{@"Game":@"Input  /  Mouse",@"Controls":@"Input  /  Key bindings",
                                  @"Video":@"Video",@"HUD":@"Interface  /  HUD",@"Network":@"Online  /  Lobby"};
    NSDictionary *terms = @{@"Game":@"sensitivity invert", @"Controls":@"movement keys jump crouch keyboard",
                              @"Video":@"fullscreen frame rate fps fov field of view", @"HUD":@"speed timer color crosshair",
                              @"Network":@"network chat nearby"};
    NSArray *tabs = panels.navigation[@"settings"];
    if (!tabs.count) tabs = @[@"Game",@"Controls",@"Video",@"HUD",@"Network"];
    for (NSString *tab in tabs)
    {
        NSString *search = [NSString stringWithFormat:@"%@ %@",namesByTab[tab],terms[tab]];
        if (settingsQuery.length && ![search localizedCaseInsensitiveContainsString:settingsQuery]) continue;
        [self button:tab title:namesByTab[tab] x:38 y:160+56*i++ w:254 h:48 active:[section isEqual:tab]];
    }
    if (!i) Text(@"No matching settings",46,177,16,Mute());
    Navigation::Heading(namesByTab[section],352,124,32,735,Light());
    if ([section isEqual:@"Network"])
    {
        Text(lobby.status,352,215,22,Accent());
        Text(@"Join or host a nearby room for map presence and text chat.",352,261,17,Mute());
        [self button:@"Lobby" title:@"Open lobby" x:352 y:319 w:226 h:45 active:YES];
        return;
    }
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
        Box(350,y,832,66,Ink(0xffffff,.07));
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
    Navigation::Heading(@"Leaderboard",282,53,28,535,Light());
    Text(_map,162,140,30,Light(),480,NSFontWeightBold);
    [self filters:162 y:197];
    [self records:162 y:265 width:606 rows:8];
    Box(800,136,322,494,Ink(0x000000,.38));
    Navigation::Heading(@"Players",820,152,22,270,Accent());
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
    Box(180,120,920,59,Ink(!best || elapsed<best ? 0x1896d3 : 0xaa4141,.38),0);
    Navigation::Heading(_map,214,132,27,512,Light());
    Text([_result[@"Practice"] boolValue] ? @"Unranked" : @"Saved locally",768,140,16,Light());
    Text(Time(elapsed),210,192,60,Accent(),474,NSFontWeightBold);
    Text([_result[@"Practice"] boolValue] ? @"Practice run" : !best || elapsed<best ? @"New personal best" : @"Run complete",218,274,18,Light());
    Text(@"PREVIOUS BEST",770,184,14,Mute());
    Text(Time(best),770,204,30,Light());
    if (best) Text([NSString stringWithFormat:@"%+.3f s",elapsed-best],770,256,20,elapsed<best ? Accent() : Ink(0xff9989));
    NSArray *splits = _result[@"Splits"];
    NSArray *prior = _result[@"Previous"];
    BOOL compare = prior.count && prior.count==splits.count;
    [self button:@"Details" title:detailed ? @"Show graph" : @"Detailed stats" x:895 y:293 w:163 h:35 active:NO];
    Navigation::Heading(detailed ? @"Stage     /     Time     /     Previous best     /     Difference" :
        compare ? @"Time against personal best" : @"Stage times   /   Seconds",218,299,18,655,Light());
    NSInteger n = MIN(7,NSInteger(splits.count));
    double peak = .001, sum = 0;
    for (NSInteger i=0;i<n;++i)
    {
        sum += [splits[i] doubleValue]-(compare ? [prior[i] doubleValue] : 0);
        peak = MAX(peak,compare ? fabs(sum) : [splits[i] doubleValue]);
    }
    CGFloat step = 829./MAX(1,n);
    if (!detailed) Box(218,compare ? 429 : 501,829,1,Mute(),0);
    NSPoint from = NSMakePoint(218,429);
    sum=0;
    for (NSInteger i=0;i<n;++i)
    {
        double seconds = [splits[i] doubleValue];
        double delta = seconds-(compare ? [prior[i] doubleValue] : 0);
        sum+=delta;
        if (detailed)
        {
            CGFloat top=343+i*29;
            Box(218,top,829,27,Ink(0xffffff,.07));
            Text([NSString stringWithFormat:@"Stage %ld",long(i+1)],233,top+4,15,Light());
            Text(Time(seconds),439,top+4,15,Light());
            Text(compare ? Time([prior[i] doubleValue]) : @"—",654,top+4,15,Mute());
            if (compare) Text([NSString stringWithFormat:@"%+.3f",delta],896,top+4,15,delta<=0 ? Accent() : Ink(Navigation::Color(@"red")));
        }
        else
        {
            CGFloat x=218+step*i;
            if (compare)
            {
                NSPoint to=NSMakePoint(x+step,429+sum*62/peak);
                NSColor *color=sum<=0 ? Accent() : Ink(Navigation::Color(@"red"));
                [color setStroke];
                auto line = [NSBezierPath bezierPath];
                line.lineWidth=3;
                [line moveToPoint:from];
                [line lineToPoint:to];
                [line stroke];
                Box(to.x-4,to.y-4,8,8,color,4);
                Text([NSString stringWithFormat:@"%+.3f",sum],to.x-85,to.y-25,15,color);
                from=to;
            }
            else
            {
                CGFloat h=121*seconds/peak;
                Box(x+2,501-h,step-10,h,Ink(Navigation::Color(@"blue"),.72));
                Text([NSString stringWithFormat:@"%.3f",seconds],x+4,477-h,15,Light());
            }
            Text([NSString stringWithFormat:@"Stage %ld",long(i+1)],x,513,15,Mute(),step-6,NSFontWeightMedium,NSTextAlignmentCenter);
        }
    }
    [self button:@"Retry" title:@"Retry" x:216 y:565 w:180 h:48 active:YES];
    [self button:@"Replay" title:@"Watch replay" x:408 y:565 w:180 h:48 active:NO];
    [self button:@"Board" title:@"Leaderboard" x:600 y:565 w:202 h:48 active:NO];
    [self button:@"Resume" title:@"Continue" x:814 y:565 w:248 h:48 active:NO];
}

- (void)customize
{
    Box(24,100,255,583,Panel());
    [self button:@"Preset" title:[NSString stringWithFormat:@"Layout %ld   ›",long([Prefs() integerForKey:@"Layout"]+1)] x:42 y:595 w:220 h:48 active:NO];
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
    [self button:@"HudPosition" title:@"Position" x:42 y:532 w:220 h:42 active:[Prefs() boolForKey:@"HudPosition"]];
}

- (void)lobbyPage
{
    CGFloat drawer = Navigation::Dimension(@"drawer-width");
    Box(1280-Navigation::Dimension(@"rightnav-width")-drawer,54,drawer,666,Panel(),0);
    [self button:@"Back" title:@"‹" x:751 y:63 w:38 h:39 active:NO];
    Navigation::Heading(@"Lobby",806,64,25,400,Light());
    Text(@"LOCAL NETWORK",751,119,14,Accent());
    Text(lobby.status,751,145,19,Light(),340);
    if (!hosting && !browsing)
    {
        Text(@"Find players on the same Wi-Fi or Ethernet network.",751,202,16,Mute(),471);
        Text(@"Chat and see which map each player is running.",751,231,16,Mute(),471);
        [self button:@"Host" title:@"Create room" x:751 y:300 w:216 h:50 active:YES];
        [self button:@"Browse" title:@"Find rooms" x:981 y:300 w:230 h:50 active:NO];
        return;
    }
    [self button:@"Leave" title:@"Leave" x:1096 y:117 w:104 h:38 active:NO];
    NSInteger i=0;
    if (browsing && !lobby.members.count)
    {
        [self button:@"RoomSearch" title:roomQuery.length ? roomQuery : editing ? @"Type a name…" : @"Search rooms" x:751 y:184 w:378 h:41 active:editing];
        [self button:@"ClearRooms" title:@"×" x:1144 y:184 w:52 h:41 active:NO];
        NSInteger index=0;
        for (NSString *room in lobby.rooms)
        {
            NSInteger target=index++;
            if (roomQuery.length && ![room localizedCaseInsensitiveContainsString:roomQuery]) continue;
            if (i>=8) break;
            [self button:[NSString stringWithFormat:@"Join%ld",long(target)] title:room x:751 y:238+i*52 w:451 h:44 active:NO];
            ++i;
        }
        return;
    }
    Text(lobby.alias,751,186,16,Accent());
    for (NSString *name in lobby.members) Text(name,751,212+23*i++,15,Light(),452);
    if (lobby.invitation)
    {
        Text(lobby.invitation,751,380,15,Light());
        [self button:@"Accept" title:@"Accept" x:968 y:374 w:106 h:36 active:YES];
        [self button:@"Decline" title:@"Decline" x:1082 y:374 w:110 h:36 active:NO];
    }
    i=0;
    for (NSString *message in lobby.messages) Text(message,751,428+i++*25,15,Light(),452);
    [self button:@"Chat" title:draft.length ? draft : @"Type a message…" x:751 y:608 w:330 h:44 active:editing];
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
        [self preview:loading || [_page isEqual:@"Maps"] ? _map : _maps.count > 2 ? _maps[2] : _maps.firstObject rect:NSMakeRect(-82+pan,-46,1444,812)];
    }
    [Ink(0x06121f,edit ? .12 : home ? .28 : loading ? .39 : .64) setFill];
    NSRectFillUsingOperation(NSMakeRect(-5000,-5000,10000,10000),NSCompositingOperationSourceOver);
    if (loading) [self loading];
    else if (edit)
    {
        [self button:@"Back" title:@"‹   Done editing" x:24 y:38 w:255 h:48 active:YES];
        [self customize];
    }
    else
    {
        if (home || [_page isEqual:@"Pause"]) [self home];
        if ([_page isEqual:@"Maps"]) [self mapsPage];
        if ([_page isEqual:@"Gallery"]) [self gallery];
        if ([_page isEqual:@"Settings"]) [self settings];
        if ([_page isEqual:@"Board"]) [self board];
        if ([_page isEqual:@"Finish"]) [self finish];
        if ([_page isEqual:@"Learn"]) [self guide];
        if ([_page isEqual:@"Lobby"]) [self lobbyPage];
        if ([_page isEqual:@"Profile"]) [self profilePage];
        if ([_page isEqual:@"QuitPrompt"])
        {
            Box(367,243,546,218,Panel());
            Navigation::Heading(_playing ? @"Leave this map?" : @"Quit Momentum?",401,277,36,494,Light());
            [self button:@"Back" title:@"Cancel" x:401 y:369 w:222 h:52 active:NO];
            [self button:_playing ? @"Home" : @"Quit" title:_playing ? @"Leave map" : @"Quit" x:647 y:369 w:222 h:52 active:YES];
        }
        else if ([_page isEqual:@"Board"] || [_page isEqual:@"Finish"])
            [self button:@"Back" title:@"‹   Back" x:132 y:53 w:118 h:44 active:NO];
        else [self navigation];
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
        if ([_page isEqual:@"Gallery"]) return [self show:@"Maps"];
        if ([_page isEqual:@"Loading"] || [_page isEqual:@"Home"]) return;
        if ([@[@"Customize",@"Lobby",@"Profile",@"QuitPrompt"] containsObject:_page]) return [self show:parent ?: (_playing ? @"Pause" : @"Home")];
        if ([_page isEqual:@"Board"] && [returnPage isEqual:@"Finish"]) return [self show:@"Finish"];
        if ([_page isEqual:@"Pause"] || [_page isEqual:@"Board"] || [_page isEqual:@"Finish"]) return _command(@"Resume");
        return [self show:_playing ? @"Pause" : @"Home"];
    }
    binding = 0;
    self.notice = nil;
    if ([key hasPrefix:@"Bind"]) { binding = [key substringFromIndex:4].integerValue+1; return; }
    if ([key isEqual:@"RestoreKeys"]) { [Prefs() removeObjectForKey:@"MovementKeys"]; return; }
    if ([key isEqual:@"Root"]) return [self show:_playing ? @"Pause" : @"Home"];
    if ([key isEqual:@"Minimize"]) { collapsed = !collapsed; return; }
    if ([key isEqual:@"Updates"]) { collapsed=NO; return [self show:_playing ? @"Pause" : @"Home"]; }
    if ([key isEqual:@"Account"]) key=@"Profile";
    if ([key isEqual:@"Guide"]) key=@"Learn";
    if ([key isEqual:@"Profile"] || [key isEqual:@"Learn"] || [key isEqual:@"QuitPrompt"]) return [self show:key];
    if ([key isEqual:@"Library"]) key = @"Maps";
    if ([key isEqual:@"Search"] || [key isEqual:@"Chat"]) { editing = YES; return; }
    if ([key isEqual:@"Details"]) { detailed=!detailed; return; }
    if ([key isEqual:@"Preset"]) { [_hud cycleLayout]; return; }
    if ([key isEqual:@"FindSetting"] || [key isEqual:@"RoomSearch"]) { editing=YES; return; }
    if ([key isEqual:@"ClearSetting"]) { settingsQuery=@""; return; }
    if ([key isEqual:@"ClearRooms"]) { roomQuery=@""; return; }
    if ([key isEqual:@"PreviousMaps"]) { mapPage=MAX(0,mapPage-1); return; }
    if ([key isEqual:@"NextMaps"]) { ++mapPage; return; }
    if ([@[@"Sort",@"Completed",@"Favorites",@"Clear"] containsObject:key] ||
        (favorites && [key hasPrefix:@"Star."])) mapPage=0;
    if ([key isEqual:@"Sort"]) { sortIndex=(sortIndex+1)%4; return; }
    if ([key isEqual:@"Completed"]) { completed=!completed; return; }
    if ([key isEqual:@"Clear"]) { query=@""; return; }
    if ([key isEqual:@"Gallery"]) return [self show:@"Gallery"];
    if ([key isEqual:@"CloseGallery"]) return [self show:@"Maps"];
    if ([key isEqual:@"Favorites"]) { favorites = !favorites; return; }
    if ([key hasPrefix:@"Map."])
    {
        self.map = [key substringFromIndex:4];
        if ([_map hasPrefix:@"Surf"]) self.profile=@"Surf";
        if ([_map hasPrefix:@"Bhop"]) self.profile=@"Bhop";
        _track=0;
        offset=0;
        return;
    }
    if ([key isEqual:@"Bhop"] || [key isEqual:@"Surf"]) { self.profile=key; offset=0; return; }
    if ([key isEqual:@"Track"])
    {
        if ([_map isEqual:@"TriggerTests"]) _track=(_track+1)%3;
        else self.notice = @"This test map has no timed tracks.";
        offset=0;
        return;
    }
    if ([key isEqual:@"Next"]) { offset += [_page isEqual:@"Board"] ? 8 : 4; return; }
    if ([key isEqual:@"Prev"]) { offset=MAX(0,offset-([_page isEqual:@"Board"] ? 8 : 4)); return; }
    if ([@[@"Game",@"Video",@"Controls",@"HUD",@"Network"] containsObject:key]) { section=key; return; }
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
        if (_playing && ![_page isEqual:@"Customize"] && ![_page isEqual:@"QuitPrompt"]) return _command(@"Resume");
        return [self perform:@"Back"];
    }
    if (editing)
    {
        BOOL rooms = [_page isEqual:@"Lobby"] && browsing && !lobby.members.count;
        BOOL chat = [_page isEqual:@"Lobby"] && !rooms;
        BOOL settings = [_page isEqual:@"Settings"];
        NSString *value = chat ? draft : rooms ? roomQuery : settings ? settingsQuery : query;
        if (event.keyCode==36) { if (chat) [self perform:@"Send"]; else editing=NO; }
        else if (event.keyCode==51 && value.length)
            value = [value substringToIndex:[value rangeOfComposedCharacterSequenceAtIndex:value.length-1].location];
        else if (value.length < 120 && event.characters.length &&
                 [event.characters rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound)
            value = [value stringByAppendingString:event.characters];
        if (event.keyCode!=36) { if (chat) draft=value; else if (rooms) roomQuery=value; else if (settings) settingsQuery=value; else { query=value; mapPage=0; } }
        self.needsDisplay=YES;
        return;
    }
    if (event.keyCode==48 && [_page isEqual:@"Board"]) [self perform:@"Back"];
    if (event.keyCode==46 && [_page isEqual:@"Maps"]) [self perform:@"Back"];
    else if (event.keyCode==46 || (event.keyCode==36 && [_page isEqual:@"Home"])) _command(@"Maps");
    else if (event.keyCode==36 && [_page isEqual:@"Maps"]) _command(@"Start");
}
@end
