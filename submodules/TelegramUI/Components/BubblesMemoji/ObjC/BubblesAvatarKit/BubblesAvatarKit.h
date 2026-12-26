#import <UIKit/UIKit.h>
#import <simd/simd.h>

NS_ASSUME_NONNULL_BEGIN

/// Apple's Animoji and Memoji renderer. AvatarKit is a private framework, so everything of it is looked up at run time:
/// a call whose class or method is gone, or that raises, returns nil or false and the caller goes without Memoji.
@interface BubblesAvatarKit : NSObject

/// Loads the frameworks on the first call, which takes a while: call it off the main thread first.
+ (BOOL)loadFrameworks;

/// The characters' names, such as "fox".
+ (NSArray<NSString *> *)animojiNames;
+ (nullable UIImage *)thumbnailForAnimojiNamed:(NSString *)name;

+ (nullable id)animojiNamed:(NSString *)name;
/// A Memoji out of what the editor made.
+ (nullable id)memojiWithData:(NSData *)data;

+ (nullable UIView *)makeView;
+ (BOOL)showAvatar:(id)avatar inView:(UIView *)view;
/// `weights` are ARKit's blend shapes by their own names.
+ (BOOL)poseAvatar:(id)avatar weights:(NSDictionary<NSString *, NSNumber *> *)weights head:(simd_quatf)head NS_SWIFT_NAME(pose(_:weights:head:));
/// Where the view's camera stands among the characters, whose heads are some 28 units tall, and its vertical field of view
/// in degrees.
+ (BOOL)cameraOfView:(UIView *)view transform:(simd_float4x4 *)transform fieldOfView:(float *)fieldOfView;
/// The unposed head's bounds and the point it turns about, in the same units.
+ (BOOL)headOfAvatar:(id)avatar min:(simd_float3 *)min max:(simd_float3 *)max neck:(simd_float3 *)neck;
/// The background is transparent.
+ (nullable UIImage *)snapshotOfView:(UIView *)view side:(CGFloat)side;

/// Apple's own Memoji editor, saving into `directory` rather than the system's store, which does not answer other apps
/// (it made the editor wait for eight attempts). `completion` gets the Memoji's data, or nil if it was cancelled; the
/// caller dismisses.
+ (nullable UIViewController *)editorWithDirectory:(NSURL *)directory completion:(void (^)(NSData * _Nullable data))completion;

@end

NS_ASSUME_NONNULL_END
