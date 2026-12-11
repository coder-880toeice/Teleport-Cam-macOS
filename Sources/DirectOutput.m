#import "DirectOutput.h"
#import <Metal/Metal.h>

// OBS installs Syphon alongside its built-in Syphon source. Resolve the optional
// framework at runtime so the webcam preview still works on Macs without OBS.
@protocol FrameServer <NSObject>
- (instancetype)initWithName:(NSString *)name device:(id<MTLDevice>)device options:(NSDictionary *)options;
- (void)publishFrameTexture:(id<MTLTexture>)texture onCommandBuffer:(id<MTLCommandBuffer>)buffer
                imageRegion:(NSRect)region flipped:(BOOL)flipped;
- (void)stop;
@end

@implementation DirectOutput {
    id<FrameServer> _server;
    id<MTLCommandQueue> _queue;
    id<MTLTexture> _texture;
    CIContext *_context;
    CGColorSpaceRef _colorSpace;
}

+ (instancetype)start { return [[self alloc] initWithOBS]; }

- (instancetype)initWithOBS {
    if (!(self = [super init])) return nil;
    NSBundle *bundle = [NSBundle bundleWithPath:@"/Applications/OBS.app/Contents/Frameworks/Syphon.framework"];
    if (![bundle load]) return nil;
    Class serverClass = [bundle classNamed:@"SyphonMetalServer"];
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!serverClass || !device) return nil;
    _queue = [device newCommandQueue];
    _context = [CIContext contextWithMTLDevice:device options:@{ kCIContextCacheIntermediates: @NO }];
    _colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    _server = [(id<FrameServer>)[serverClass alloc] initWithName:@"Teleport Cam Video" device:device options:nil];
    if (!_server || !_queue) return nil;
    return self;
}

- (void)sendImage:(CIImage *)image {
    NSUInteger w = (NSUInteger)CGRectGetWidth(image.extent), h = (NSUInteger)CGRectGetHeight(image.extent);
    if (!_server || !w || !h) return;
    if (_texture.width != w || _texture.height != h) {
        MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
            width:w height:h mipmapped:NO];
        descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite | MTLTextureUsageRenderTarget;
        _texture = [_queue.device newTextureWithDescriptor:descriptor];
    }
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    if (!buffer || !_texture) return;
    [_context render:image toMTLTexture:_texture commandBuffer:buffer bounds:image.extent colorSpace:_colorSpace];
    [_server publishFrameTexture:_texture onCommandBuffer:buffer imageRegion:NSMakeRect(0, 0, w, h) flipped:NO];
    [buffer commit];
}

- (void)stop {
    [_server stop];
    _server = nil;
}

- (void)dealloc {
    [self stop];
    if (_colorSpace) CGColorSpaceRelease(_colorSpace);
}
@end
