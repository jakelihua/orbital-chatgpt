#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

void OrbitalConfigurePage(WKWebViewConfiguration *configuration, NSDictionary *settings, BOOL desktopMode);

@interface DesktopOverlay : NSObject
@property (nonatomic) BOOL autoEnabled;
- (void)previewWithSettings:(NSDictionary *)settings completion:(void (^)(BOOL requested))completion;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
