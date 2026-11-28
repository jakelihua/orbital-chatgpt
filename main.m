#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "DesktopOverlay.h"

@interface Studio : NSObject <NSApplicationDelegate, WKScriptMessageHandler, WKUIDelegate>
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) DesktopOverlay *overlay;
@property (nonatomic, strong) NSStatusItem *statusItem;
@end

@implementation Studio
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    NSDictionary *settings = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"OrbitalSettings"] ?: @{};
    self.overlay = [DesktopOverlay new];
    self.overlay.autoEnabled = [settings[@"autoStart"] boolValue];
    OrbitalConfigurePage(configuration, settings, NO);
    [configuration.userContentController addScriptMessageHandler:self name:@"orbitalSave"];
    [configuration.userContentController addScriptMessageHandler:self name:@"orbitalDesktopStart"];

    NSRect size = NSMakeRect(0, 0, 1120, 785);
    NSWindowStyleMask flags = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
        NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView;
    self.window = [[NSWindow alloc] initWithContentRect:size styleMask:flags backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.title = @"Orbital";
    self.window.titleVisibility = NSWindowTitleHidden;
    self.window.titlebarAppearsTransparent = YES;
    self.window.movableByWindowBackground = YES;
    self.window.contentMinSize = NSMakeSize(570, 570);
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.window.backgroundColor = [NSColor colorWithSRGBRed:0.063 green:0.063 blue:0.09 alpha:1];

    self.webView = [[WKWebView alloc] initWithFrame:size configuration:configuration];
    if (@available(macOS 12.0, *)) self.webView.underPageBackgroundColor = self.window.backgroundColor;
    self.webView.UIDelegate = self;
    self.window.contentView = self.webView;

    NSURL *folder = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"ui" isDirectory:YES];
    NSURL *index = [folder URLByAppendingPathComponent:@"index.html"];
    [self.webView loadFileURL:index allowingReadAccessToURL:folder];
    [self makeMenu];
    [self makeStatusItem];
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)webView:(WKWebView *)webView runOpenPanelWithParameters:(WKOpenPanelParameters *)parameters
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(NSArray<NSURL *> *))completionHandler {
    if (!frame.isMainFrame) { completionHandler(nil); return; }
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.prompt = @"载入画面";
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = parameters.allowsMultipleSelection;
    panel.allowedContentTypes = @[UTTypeImage, UTTypeMovie];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        completionHandler(response == NSModalResponseOK ? panel.URLs : nil);
    }];
}

- (void)makeMenu {
    NSMenu *menu = [NSMenu new];
    NSMenuItem *app = [NSMenuItem new];
    [menu addItem:app];
    app.submenu = [NSMenu new];
    [app.submenu addItemWithTitle:@"退出 Orbital" action:@selector(terminate:) keyEquivalent:@"q"];
    NSApp.mainMenu = menu;
}

- (void)makeStatusItem {
    self.statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"sparkles" accessibilityDescription:@"Orbital"];
    NSMenu *menu = [NSMenu new];
    NSMenuItem *studio = [menu addItemWithTitle:@"打开 Orbital 设置" action:@selector(showStudio:) keyEquivalent:@""];
    studio.target = self;
    NSMenuItem *stop = [menu addItemWithTitle:@"关闭 ChatGPT 浮层" action:@selector(stopOverlay:) keyEquivalent:@""];
    stop.target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"退出 Orbital" action:@selector(terminate:) keyEquivalent:@""];
    self.statusItem.menu = menu;
}

- (void)showStudio:(id)sender {
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)stopOverlay:(id)sender {
    [self.overlay stop];
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!message.frameInfo.isMainFrame || message.webView != self.webView ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *payload = message.body;
    NSArray *keys = @[@"intro", @"loop", @"fade", @"opacity", @"autoStart"];
    for (NSString *key in keys) {
        if (![payload[key] isKindOfClass:NSNumber.class]) return;
    }
    NSDictionary *settings = [payload dictionaryWithValuesForKeys:keys];
    if ([message.name isEqual:@"orbitalSave"]) {
        [NSUserDefaults.standardUserDefaults setObject:settings forKey:@"OrbitalSettings"];
        self.overlay.autoEnabled = [settings[@"autoStart"] boolValue];
    } else if ([message.name isEqual:@"orbitalDesktopStart"]) {
        [self.overlay previewWithSettings:settings completion:^(BOOL requested) {
            NSString *feedback = requested ? @"正在切换到 ChatGPT" : @"找不到 ChatGPT 桌面端";
            NSString *script = [NSString stringWithFormat:@"document.getElementById('desktop-status').textContent = '%@'", feedback];
            [self.webView evaluateJavaScript:script completionHandler:nil];
        }];
    }
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)hasVisibleWindows {
    [self showStudio:nil];
    return YES;
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return !self.overlay.autoEnabled;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self.overlay stop];
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        Studio *studio = [Studio new];
        app.delegate = studio;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        [app run];
    }
    return 0;
}
