#import "DesktopOverlay.h"

static NSString *const ChatGPTBundleID = @"com.openai.codex";
static NSString *const ClassicBundleID = @"com.openai.chat";

void OrbitalConfigurePage(WKWebViewConfiguration *configuration, NSDictionary *settings, BOOL desktopMode) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings options:0 error:nil];
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.orbitalSettings = %@; window.orbitalDesktop = %@;",
        json, desktopMode ? @"true" : @"false"];
    WKUserScript *userScript = [[WKUserScript alloc] initWithSource:script
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES];
    [configuration.userContentController addUserScript:userScript];
}

static BOOL IsChatGPT(NSRunningApplication *app) {
    return [app.bundleIdentifier isEqual:ChatGPTBundleID] || [app.bundleIdentifier isEqual:ClassicBundleID];
}

static NSRect ChatGPTWindowFrame(pid_t pid) {
    NSArray<NSDictionary *> *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    CGRect largest = CGRectZero;
    CGFloat area = 0;
    for (NSDictionary *window in windows) {
        if ([window[(__bridge NSString *)kCGWindowOwnerPID] intValue] != pid ||
            [window[(__bridge NSString *)kCGWindowLayer] integerValue] != 0 ||
            [window[(__bridge NSString *)kCGWindowAlpha] doubleValue] <= 0) continue;
        NSDictionary *bounds = window[(__bridge NSString *)kCGWindowBounds];
        CGRect frame;
        if (!bounds || !CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)bounds, &frame)) continue;
        CGFloat candidateArea = CGRectGetWidth(frame) * CGRectGetHeight(frame);
        if (CGRectGetWidth(frame) < 360 || CGRectGetHeight(frame) < 245 || candidateArea <= area) continue;
        largest = frame;
        area = candidateArea;
    }
    NSScreen *primary = NSScreen.screens.firstObject;
    if (!primary || area == 0) return NSZeroRect;
    return NSMakeRect(largest.origin.x, NSMaxY(primary.frame) - CGRectGetMaxY(largest),
        largest.size.width, largest.size.height);
}

@interface OrbitalPanel : NSPanel
@end

@implementation OrbitalPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface DesktopOverlay () <WKNavigationDelegate, WKScriptMessageHandler>
@property (nonatomic, strong) NSPanel *panel;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, copy) NSDictionary *settings;
@property (nonatomic) pid_t targetPID;
@property (nonatomic) NSTimeInterval deadline;
@property (nonatomic) BOOL started;
@end

@implementation DesktopOverlay
- (instancetype)init {
    self = [super init];
    if (self) {
        NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
        [center addObserver:self selector:@selector(appLaunched:) name:NSWorkspaceDidLaunchApplicationNotification object:nil];
        [center addObserver:self selector:@selector(appTerminated:) name:NSWorkspaceDidTerminateApplicationNotification object:nil];
        [center addObserver:self selector:@selector(workspaceChanged:) name:NSWorkspaceDidActivateApplicationNotification object:nil];
        [center addObserver:self selector:@selector(workspaceChanged:) name:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
        [center addObserver:self selector:@selector(workspaceChanged:) name:NSWorkspaceDidWakeNotification object:nil];
    }
    return self;
}

- (void)previewWithSettings:(NSDictionary *)settings completion:(void (^)(BOOL))completion {
    NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
    NSRunningApplication *active = workspace.frontmostApplication;
    if (!IsChatGPT(active)) {
        active = [NSRunningApplication runningApplicationsWithBundleIdentifier:ChatGPTBundleID].firstObject ?:
            [NSRunningApplication runningApplicationsWithBundleIdentifier:ClassicBundleID].firstObject;
    }
    if (active) {
        [self beginForApp:active settings:settings];
        [active activateWithOptions:0];
        completion(YES);
        return;
    }

    NSURL *url = [workspace URLForApplicationWithBundleIdentifier:ChatGPTBundleID] ?:
        [workspace URLForApplicationWithBundleIdentifier:ClassicBundleID];
    if (!url) {
        completion(NO);
        return;
    }
    [workspace openApplicationAtURL:url configuration:NSWorkspaceOpenConfiguration.configuration
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (app && !error) [self beginForApp:app settings:settings];
                completion(app != nil && error == nil);
            });
        }];
}

- (void)beginForApp:(NSRunningApplication *)app settings:(NSDictionary *)settings {
    [self stop];
    self.settings = settings;
    self.targetPID = app.processIdentifier;
    self.deadline = NSProcessInfo.processInfo.systemUptime + 20;
    __weak DesktopOverlay *weakSelf = self;
    self.timer = [NSTimer timerWithTimeInterval:0.09 repeats:YES block:^(NSTimer *timer) {
        DesktopOverlay *overlay = weakSelf;
        if (overlay) [overlay refresh];
        else [timer invalidate];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self refresh];
}

- (void)appLaunched:(NSNotification *)notification {
    NSRunningApplication *app = notification.userInfo[NSWorkspaceApplicationKey];
    if (!self.autoEnabled || !IsChatGPT(app)) return;
    NSDictionary *settings = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"OrbitalSettings"] ?: @{};
    if (![settings[@"intro"] boolValue] && ![settings[@"loop"] boolValue]) return;
    [self beginForApp:app settings:settings];
}

- (void)appTerminated:(NSNotification *)notification {
    NSRunningApplication *app = notification.userInfo[NSWorkspaceApplicationKey];
    if (self.targetPID > 0 && app.processIdentifier == self.targetPID) [self stop];
}

- (void)workspaceChanged:(NSNotification *)notification {
    [self refresh];
}

- (void)refresh {
    if (self.targetPID <= 0) return;
    if (!self.started && NSProcessInfo.processInfo.systemUptime > self.deadline) {
        [self stop];
        return;
    }
    NSRunningApplication *frontmost = NSWorkspace.sharedWorkspace.frontmostApplication;
    NSRect frame = frontmost.processIdentifier == self.targetPID ? ChatGPTWindowFrame(self.targetPID) : NSZeroRect;
    if (NSIsEmptyRect(frame)) {
        if (self.panel.visible) [self.panel orderOut:nil];
        return;
    }
    if (!self.panel) [self createPanelAt:frame];
    if (!NSEqualRects(frame, self.panel.frame)) [self.panel setFrame:frame display:YES];
    if (self.started && !self.panel.visible) [self.panel orderFrontRegardless];
}

- (void)createPanelAt:(NSRect)frame {
    self.panel = [[OrbitalPanel alloc] initWithContentRect:frame
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    self.panel.ignoresMouseEvents = YES;
    self.panel.hasShadow = NO;
    self.panel.level = NSFloatingWindowLevel;
    self.panel.hidesOnDeactivate = NO;
    self.panel.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace |
        NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorTransient |
        NSWindowCollectionBehaviorIgnoresCycle;
    self.panel.alphaValue = 0;

    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    OrbitalConfigurePage(configuration, self.settings, YES);
    [configuration.userContentController addScriptMessageHandler:self name:@"orbitalOverlayFrame"];
    self.webView = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)
        configuration:configuration];
    self.webView.navigationDelegate = self;
    self.panel.contentView = self.webView;

    NSURL *folder = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"ui" isDirectory:YES];
    [self.webView loadFileURL:[folder URLByAppendingPathComponent:@"index.html"] allowingReadAccessToURL:folder];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView == self.webView) {
        [webView evaluateJavaScript:@"window.orbitalPlayDesktop(); true;" completionHandler:^(id result, NSError *error) {
            if (error && webView == self.webView) [self stop];
        }];
    }
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!message.frameInfo.isMainFrame || message.webView != self.webView ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *data = message.body;
    if ([data[@"finished"] boolValue]) {
        [self stop];
        return;
    }
    if (![data[@"opacity"] isKindOfClass:NSNumber.class]) return;
    self.panel.alphaValue = fmax(0, fmin([data[@"opacity"] doubleValue], 1));
    if (!self.started) {
        self.started = YES;
        [self refresh];
    }
}

- (void)stop {
    [self.timer invalidate];
    self.timer = nil;
    self.targetPID = 0;
    self.started = NO;
    [self.webView.configuration.userContentController removeScriptMessageHandlerForName:@"orbitalOverlayFrame"];
    [self.webView stopLoading];
    [self.panel orderOut:nil];
    [self.panel close];
    self.webView = nil;
    self.panel = nil;
}
@end
