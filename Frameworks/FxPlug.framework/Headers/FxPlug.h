#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreMedia/CoreMedia.h>
#import <Metal/Metal.h>

#pragma mark - FxRect

typedef struct FxRect {
    int left;
    int bottom;
    int right;
    int top;
} FxRect;

@interface NSValue (FxRectExtensions)
@property (readonly) FxRect fxRectValue;
@property (readonly) FxRect rectValue;
+ (NSValue * _Nonnull)valueWithFxRect:(FxRect)rect;
@end

#pragma mark - FxImageTileRequest

typedef NS_ENUM(NSUInteger, FxImageTileRequestSource) {
    kFxImageTileRequestSourceNone       = 0,
    kFxImageTileRequestSourceEffectClip = 1,
    kFxImageTileRequestSourceParameter  = 2,
    kFxImageTileRequestSourceOutput     = 3
};

@interface FxImageTileRequest : NSObject <NSSecureCoding>
@property (readonly) FxImageTileRequestSource source;
@property (readonly) CMTime requestTime;
@property (readonly) BOOL includeLeadingFilters;
@property (readonly) UInt32 parameterID;
- (nullable instancetype)initWithSource:(FxImageTileRequestSource)source
                                   time:(CMTime)time
                         includeFilters:(BOOL)includeFilters
                            parameterID:(UInt32)parameterID;
@end

#pragma mark - Property Constants (Exact Apple FxPlug 4 Runtime Keys)

static NSString * const _Nonnull kFxPropertyKey_MayRemapTime = @"MayRemapTime";
static NSString * const _Nonnull kFxPropertyKey_PixelTransformSupport = @"PixelTransformSupport";
static NSString * const _Nonnull kFxPropertyKey_NeedsFullBuffer = @"NeedsFullBuffer";
static NSString * const _Nonnull kFxPropertyKey_VariesWhenParamsAreStatic = @"VariesWhenParamsAreStatic";
static NSString * const _Nonnull kFxPropertyKey_DesiredProcessingColorInfo = @"DesiredProcessingColorInfo";

typedef NS_ENUM(NSUInteger, FxPixelTransformSupport) {
    kFxPixelTransform_Scale = 1,
    kFxPixelTransform_ScaleTranslate = 3,
    kFxPixelTransform_Full = 6
};

typedef NS_ENUM(NSUInteger, FxImageOrigin) {
    kFxImageOrigin_BOTTOM_LEFT = 0,
    kFxImageOrigin_TOP_LEFT = 2
};

typedef NS_ENUM(NSUInteger, FxImageColorInfo) {
    kFxImageColorInfo_RGB_LINEAR = 0,
    kFxImageColorInfo_RGB_GAMMA_VIDEO = 2
};

typedef NS_OPTIONS(UInt32, FxParameterFlags) {
    kFxParameterFlag_DEFAULT = 0,
    kFxParameterFlag_NOT_ANIMATABLE = 1 << 0,
    kFxParameterFlag_HIDDEN = 1 << 1
};

#pragma mark - Protocols for Parameter APIs

@protocol PROAPIAccessing <NSObject>
- (nullable id)apiForProtocol:(Protocol * _Nonnull)protocol NS_SWIFT_NAME(api(for:));
@end

@protocol FxParameterCreationAPI_v5 <NSObject>
- (BOOL)addFloatSliderWithName:(NSString * _Nonnull)name
                   parameterID:(UInt32)parameterID
                  defaultValue:(double)defaultValue
                  parameterMin:(double)parameterMin
                  parameterMax:(double)parameterMax
                     sliderMin:(double)sliderMin
                     sliderMax:(double)sliderMax
                         delta:(double)delta
                parameterFlags:(UInt32)flags;

- (BOOL)addIntSliderWithName:(NSString * _Nonnull)name
                 parameterID:(UInt32)parameterID
                defaultValue:(int)defaultValue
                parameterMin:(int)parameterMin
                parameterMax:(int)parameterMax
                   sliderMin:(int)sliderMin
                   sliderMax:(int)sliderMax
                       delta:(int)delta
              parameterFlags:(UInt32)flags;

- (BOOL)addPopupMenuWithName:(NSString * _Nonnull)name
                 parameterID:(UInt32)parameterID
                defaultValue:(UInt32)defaultValue
                 menuEntries:(NSArray<NSString *> * _Nonnull)entries
              parameterFlags:(UInt32)flags;

- (BOOL)addToggleButtonWithName:(NSString * _Nonnull)name
                    parameterID:(UInt32)parameterID
                   defaultValue:(BOOL)defaultValue
                 parameterFlags:(UInt32)flags;

- (BOOL)addImageReferenceWithName:(NSString * _Nonnull)name
                      parameterID:(UInt32)parameterID
                   parameterFlags:(UInt32)flags;

- (BOOL)startParameterSubGroup:(NSString * _Nonnull)name
                   parameterID:(UInt32)parameterID
                parameterFlags:(UInt32)flags;

- (BOOL)endParameterSubGroup;
@end

@protocol FxParameterRetrievalAPI_v6 <NSObject>
- (BOOL)getFloatValue:(double * _Nonnull)value fromParameter:(UInt32)parameterID atTime:(CMTime)time;
- (BOOL)getIntValue:(int * _Nonnull)value fromParameter:(UInt32)parameterID atTime:(CMTime)time;
- (BOOL)getBoolValue:(BOOL * _Nonnull)value fromParameter:(UInt32)parameterID atTime:(CMTime)time;
@end

#pragma mark - FxTimingAPI_v4

@protocol FxTimingAPI_v4 <NSObject>
- (void)startTimeForEffect:(CMTime * _Nonnull)startTime;
- (void)durationTimeForEffect:(CMTime * _Nonnull)duration;
- (void)frameDuration:(CMTime * _Nonnull)frameDuration;
@end

#pragma mark - FxImageTile

@interface FxImageTile : NSObject
@property (readonly) UInt64 deviceRegistryID;
@property (readonly) FxRect tilePixelBounds;
@property (readonly) FxRect imagePixelBounds;
@property (readonly) IOSurfaceRef _Nullable ioSurface;
@property (readonly) FxImageOrigin imageOrigin;
@property (readonly) FxImageTileRequestSource imageSource;
@property (readonly) UInt32 parameterID;
@property (readonly) CMTime mediaTime;
@property (readonly, nullable) NSError *requestError;
@property (readonly) double scaleX;
@property (readonly) double scaleY;
@property (readonly, nullable) CGColorSpaceRef colorSpace;
@property (readonly) NSUInteger colorSpaceType;
- (nullable id<MTLTexture>)metalTextureForDevice:(id<MTLDevice> _Nonnull)device NS_SWIFT_NAME(metalTexture(for:));
@end

#pragma mark - FxTileableEffect Protocol

@protocol FxTileableEffect <NSObject>

- (nullable instancetype)initWithAPIManager:(id<PROAPIAccessing> _Nonnull)apiManager;

- (BOOL)properties:(NSDictionary * _Nullable * _Nonnull)properties
             error:(NSError * _Nullable * _Nullable)error;

- (BOOL)addParametersWithError:(NSError * _Nullable * _Nullable)error;

- (BOOL)pluginState:(NSData * _Nullable * _Nonnull)pluginState
             atTime:(CMTime)renderTime
            quality:(NSUInteger)qualityLevel
              error:(NSError * _Nullable * _Nullable)error;

- (BOOL)destinationImageRect:(FxRect * _Nonnull)destinationImageRect
                 sourceImages:(NSArray<FxImageTile *> * _Nonnull)sourceImages
             destinationImage:(FxImageTile * _Nonnull)destinationImage
                  pluginState:(NSData * _Nullable)pluginState
                       atTime:(CMTime)renderTime
                        error:(NSError * _Nullable * _Nullable)error;

- (BOOL)sourceTileRect:(FxRect * _Nonnull)sourceTileRect
       sourceImageIndex:(NSUInteger)sourceImageIndex
           sourceImages:(NSArray<FxImageTile *> * _Nonnull)sourceImages
    destinationTileRect:(FxRect)destinationTileRect
       destinationImage:(FxImageTile * _Nonnull)destinationImage
            pluginState:(NSData * _Nullable)pluginState
                 atTime:(CMTime)renderTime
                  error:(NSError * _Nullable * _Nullable)error;

- (BOOL)renderDestinationImage:(FxImageTile * _Nonnull)destinationImage
                  sourceImages:(NSArray<FxImageTile *> * _Nonnull)sourceImages
                   pluginState:(NSData * _Nullable)pluginState
                        atTime:(CMTime)renderTime
                         error:(NSError * _Nullable * _Nullable)error;

@optional
- (BOOL)scheduleInputs:(NSArray<FxImageTileRequest *> * _Nullable * _Nonnull)outputImageTileRequests
       withPluginState:(NSData * _Nullable)pluginState
                atTime:(CMTime)requestTime
                 error:(NSError * _Nullable * _Nullable)error;

@end

#pragma mark - FxPrincipal

@interface FxPrincipal : NSObject
+ (void)startServicePrincipal;
@end
