#import <BubblesAvatarKit/BubblesAvatarKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>

#define BUBBLES_SEND(ret, ...) ((ret (*)(id, SEL, ##__VA_ARGS__))objc_msgSend)

static SEL bubblesSelector(NSString *name) {
    return NSSelectorFromString(name);
}

/// The class itself as a receiver, if it has the class method.
static id _Nullable bubblesClass(NSString *name, NSString *classMethod) {
    Class c = NSClassFromString(name);
    return [c respondsToSelector:bubblesSelector(classMethod)] ? (id)c : nil;
}

/// The editor's delegate; the editor holds it weakly, so it lives as an associated object of the presented controller.
@interface BubblesMemojiEditorDelegate : NSObject
@property (nonatomic, copy, nullable) void (^completion)(NSData * _Nullable);
@end

@implementation BubblesMemojiEditorDelegate

- (void)finish:(NSData * _Nullable)data {
    void (^completion)(NSData * _Nullable) = self.completion;
    self.completion = nil;
    if (completion) {
        completion(data);
    }
}

- (void)avatarEditorViewController:(id)editor didFinishWithAvatarRecord:(id)record {
    NSData *data = nil;
    if ([record respondsToSelector:bubblesSelector(@"avatarData")]) {
        data = BUBBLES_SEND(id)(record, bubblesSelector(@"avatarData"));
    }
    [self finish:[data isKindOfClass:[NSData class]] ? data : nil];
}

- (void)avatarEditorViewControllerDidCancel:(id)editor {
    [self finish:nil];
}

@end

@implementation BubblesAvatarKit

+ (BOOL)loadFrameworks {
    static BOOL available = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        for (NSString *name in @[@"AvatarKit", @"AvatarPersistence", @"AvatarUI"]) {
            dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", name, name].UTF8String, RTLD_NOW);
        }
        Class view = NSClassFromString(@"AVTView");
        Class avatar = NSClassFromString(@"AVTAvatar");
        Class pose = NSClassFromString(@"AVTAvatarPose");
        available = [view isSubclassOfClass:[UIView class]]
            && [view instancesRespondToSelector:bubblesSelector(@"setAvatar:")]
            && [view instancesRespondToSelector:bubblesSelector(@"snapshotWithSize:scaleFactor:")]
            && [avatar instancesRespondToSelector:bubblesSelector(@"setPose:")]
            && [pose instancesRespondToSelector:bubblesSelector(@"setWeight:forBlendShapeNamed:")]
            && [pose instancesRespondToSelector:bubblesSelector(@"setNeckOrientation:")]
            && bubblesClass(@"AVTAnimoji", @"animojiNamed:") != nil;
    });
    return available;
}

+ (NSArray<NSString *> *)animojiNames {
    if (![self loadFrameworks]) {
        return @[];
    }
    @try {
        id animoji = bubblesClass(@"AVTAnimoji", @"animojiNames");
        id names = animoji ? BUBBLES_SEND(id)(animoji, bubblesSelector(@"animojiNames")) : nil;
        return [names isKindOfClass:[NSArray class]] ? names : @[];
    } @catch (NSException *e) {
        return @[];
    }
}

+ (UIImage *)thumbnailForAnimojiNamed:(NSString *)name {
    if (![self loadFrameworks]) {
        return nil;
    }
    @try {
        id animoji = bubblesClass(@"AVTAnimoji", @"thumbnailForAnimojiNamed:options:");
        id image = animoji ? BUBBLES_SEND(id, id, id)(animoji, bubblesSelector(@"thumbnailForAnimojiNamed:options:"), name, nil) : nil;
        return [image isKindOfClass:[UIImage class]] ? image : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

+ (id)animojiNamed:(NSString *)name {
    if (![self loadFrameworks]) {
        return nil;
    }
    @try {
        return BUBBLES_SEND(id, id)(bubblesClass(@"AVTAnimoji", @"animojiNamed:"), bubblesSelector(@"animojiNamed:"), name);
    } @catch (NSException *e) {
        return nil;
    }
}

+ (id)memojiWithData:(NSData *)data {
    if (![self loadFrameworks]) {
        return nil;
    }
    @try {
        NSError *error = nil;
        id avatar = bubblesClass(@"AVTAvatar", @"avatarWithDataRepresentation:error:");
        return avatar ? BUBBLES_SEND(id, id, NSError **)(avatar, bubblesSelector(@"avatarWithDataRepresentation:error:"), data, &error) : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

+ (UIView *)makeView {
    if (![self loadFrameworks]) {
        return nil;
    }
    @try {
        UIView *view = [[NSClassFromString(@"AVTView") alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)];
        if ([view respondsToSelector:bubblesSelector(@"setRendersContinuously:")]) {
            BUBBLES_SEND(void, BOOL)(view, bubblesSelector(@"setRendersContinuously:"), YES);
        }
        return view;
    } @catch (NSException *e) {
        return nil;
    }
}

+ (BOOL)showAvatar:(id)avatar inView:(UIView *)view {
    @try {
        BUBBLES_SEND(void, id)(view, bubblesSelector(@"setAvatar:"), avatar);
        return YES;
    } @catch (NSException *e) {
        return NO;
    }
}

+ (BOOL)poseAvatar:(id)avatar weights:(NSDictionary<NSString *, NSNumber *> *)weights head:(simd_quatf)head {
    @try {
        id pose = [NSClassFromString(@"AVTAvatarPose") new];
        SEL setWeight = bubblesSelector(@"setWeight:forBlendShapeNamed:");
        for (NSString *name in weights) {
            BUBBLES_SEND(void, double, id)(pose, setWeight, weights[name].doubleValue, name);
        }
        BUBBLES_SEND(void, simd_quatf)(pose, bubblesSelector(@"setNeckOrientation:"), head);
        BUBBLES_SEND(void, id)(avatar, bubblesSelector(@"setPose:"), pose);
        return YES;
    } @catch (NSException *e) {
        return NO;
    }
}

/// The node's place in the world. `worldTransform` is a simd matrix in AvatarKit's newer engine and SceneKit's own in the
/// older one, which returns another way: only the one that is checked is called.
static BOOL bubblesWorldTransform(id node, simd_float4x4 *result) {
    SEL simd = bubblesSelector(@"simdWorldTransform");
    SEL plain = bubblesSelector(@"worldTransform");
    SEL selector = NULL;
    if ([node respondsToSelector:simd]) {
        selector = simd;
    } else if ([node respondsToSelector:plain]) {
        const char *type = method_getTypeEncoding(class_getInstanceMethod([node class], plain));
        if (type && strncmp(type, "{?=[4]", 6) == 0) {
            selector = plain;
        }
    }
    if (!selector) {
        return NO;
    }
    *result = BUBBLES_SEND(simd_float4x4)(node, selector);
    return YES;
}

+ (BOOL)cameraOfView:(UIView *)view transform:(simd_float4x4 *)transform fieldOfView:(float *)fieldOfView {
    @try {
        SEL pointOfView = bubblesSelector(@"pointOfView");
        id node = [view respondsToSelector:pointOfView] ? BUBBLES_SEND(id)(view, pointOfView) : nil;
        id camera = [node respondsToSelector:bubblesSelector(@"camera")] ? BUBBLES_SEND(id)(node, bubblesSelector(@"camera")) : nil;
        if (!camera || !bubblesWorldTransform(node, transform)) {
            return NO;
        }
        *fieldOfView = [[camera valueForKey:@"fieldOfView"] floatValue];
        return *fieldOfView > 1.0f && *fieldOfView < 170.0f;
    } @catch (NSException *e) {
        return NO;
    }
}

+ (BOOL)headOfAvatar:(id)avatar min:(simd_float3 *)min max:(simd_float3 *)max neck:(simd_float3 *)neck {
    @try {
        SEL headNode = bubblesSelector(@"headNode");
        SEL neckNode = bubblesSelector(@"neckNode");
        SEL bounds = bubblesSelector(@"getBoundingBoxMin:max:");
        if (![avatar respondsToSelector:headNode] || ![avatar respondsToSelector:neckNode]) {
            return NO;
        }
        id head = BUBBLES_SEND(id)(avatar, headNode);
        Method method = head ? class_getInstanceMethod([head class], bounds) : NULL;
        simd_float4x4 neckTransform;
        // SceneKit's vectors are three floats, the newer engine's a simd vector: only the latter is read.
        if (!method || !strstr(method_getTypeEncoding(method), "^16^") || strstr(method_getTypeEncoding(method), "SCNVector3") || !bubblesWorldTransform(BUBBLES_SEND(id)(avatar, neckNode), &neckTransform)) {
            return NO;
        }
        if (!BUBBLES_SEND(BOOL, simd_float3 *, simd_float3 *)(head, bounds, min, max)) {
            return NO;
        }
        *neck = neckTransform.columns[3].xyz;
        return YES;
    } @catch (NSException *e) {
        return NO;
    }
}

+ (UIImage *)snapshotOfView:(UIView *)view side:(CGFloat)side {
    @try {
        id image = BUBBLES_SEND(id, CGSize, float)(view, bubblesSelector(@"snapshotWithSize:scaleFactor:"), CGSizeMake(side, side), 1.0f);
        return [image isKindOfClass:[UIImage class]] ? image : nil;
    } @catch (NSException *e) {
        return nil;
    }
}

/// A store of AvatarUI's that keeps its records in our own folder.
+ (id)storeWithDirectory:(NSURL *)directory {
    Class backendClass = NSClassFromString(@"AVTArchiverBasedStoreBackend");
    Class persistenceClass = NSClassFromString(@"AVTPAvatarStore");
    Class storeClass = NSClassFromString(@"AVTAvatarStore");
    SEL initBackend = bubblesSelector(@"initWithStoreLocation:domainIdentifier:environment:");
    SEL initPersistence = bubblesSelector(@"initWithBackend:backendAccessQueue:puppetStore:stickerBackend:environment:");
    SEL initStore = bubblesSelector(@"initWithPersistenceAvatarStore:");
    id environmentClass = bubblesClass(@"AVTCoreEnvironment", @"defaultEnvironment");
    if (!environmentClass || ![backendClass instancesRespondToSelector:initBackend] || ![persistenceClass instancesRespondToSelector:initPersistence] || ![storeClass instancesRespondToSelector:initStore]) {
        return nil;
    }
    [[NSFileManager defaultManager] createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil];
    id environment = BUBBLES_SEND(id)(environmentClass, bubblesSelector(@"defaultEnvironment"));
    id backend = BUBBLES_SEND(id, id, id, id)([backendClass alloc], initBackend, directory, @"bubbles", environment);
    id puppets = [NSClassFromString(@"AVTPuppetStore") new];
    id persistence = BUBBLES_SEND(id, id, id, id, id, id)([persistenceClass alloc], initPersistence, backend, dispatch_queue_create("BubblesMemojiStore", DISPATCH_QUEUE_SERIAL), puppets, nil, environment);
    return persistence ? BUBBLES_SEND(id, id)([storeClass alloc], initStore, persistence) : nil;
}

+ (UIViewController *)editorWithDirectory:(NSURL *)directory completion:(void (^)(NSData * _Nullable))completion {
    if (![self loadFrameworks]) {
        return nil;
    }
    @try {
        id editorClass = bubblesClass(@"AVTAvatarEditorViewController", @"viewControllerForCreatingAvatarInStore:");
        id store = [self storeWithDirectory:directory];
        if (!editorClass || !store) {
            return nil;
        }
        UIViewController *controller = BUBBLES_SEND(id, id)(editorClass, bubblesSelector(@"viewControllerForCreatingAvatarInStore:"), store);
        if (![controller isKindOfClass:[UIViewController class]]) {
            return nil;
        }
        id editor = [controller isKindOfClass:[UINavigationController class]] ? ((UINavigationController *)controller).topViewController : controller;
        if (![editor respondsToSelector:bubblesSelector(@"setDelegate:")]) {
            return nil;
        }
        BubblesMemojiEditorDelegate *delegate = [[BubblesMemojiEditorDelegate alloc] init];
        delegate.completion = completion;
        BUBBLES_SEND(void, id)(editor, bubblesSelector(@"setDelegate:"), delegate);
        if (![controller isKindOfClass:[UINavigationController class]]) {
            controller = [[UINavigationController alloc] initWithRootViewController:controller];
        }
        static char delegateKey;
        objc_setAssociatedObject(controller, &delegateKey, delegate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return controller;
    } @catch (NSException *e) {
        return nil;
    }
}

@end
