#import <Foundation/Foundation.h>
#import <CoreImage/CoreImage.h>

NS_ASSUME_NONNULL_BEGIN
@interface DirectOutput : NSObject
+ (nullable instancetype)start;
- (void)sendImage:(CIImage *)image;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
