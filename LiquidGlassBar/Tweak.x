#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// LiquidGlassBar: interfaz de YouTube con estilo Liquid Glass (iOS 26+).
// - Barra inferior flotante de vidrio, con burbuja en la pestaña elegida y que se encoge al bajar.
// - El contenido pasa por detrás de la barra.
// - Botones de arriba, mini reproductor y menús con vidrio.
// En iOS anteriores a 26 no cambia nada.
// UIGlassEffect se busca en tiempo de ejecución porque el SDK con el que se compila (16.5) no lo trae.
//
// Configuración remota: al abrir la app se lee config.json desde GitHub, así se puede apagar o ajustar
// cada parte sin volver a armar el IPA (el cambio se aplica la siguiente vez que se abre la app).

@interface YTQTMButton : UIButton
@end

@interface YTIPivotBarItemRenderer : NSObject
- (NSString *)pivotIdentifier;
@end

@interface YTPivotBarView : UIView
@end

@interface YTPivotBarItemView : UIView
@property (nonatomic, strong, readwrite) YTIPivotBarItemRenderer *renderer;
@property (nonatomic, strong, readwrite) YTQTMButton *navigationButton;
@end

@interface YTPivotBarViewController : UIViewController
- (NSString *)selectedPivotIdentifier;
- (YTPivotBarView *)pivotBarView;
- (void)selectItemWithPivotIdentifier:(NSString *)identifier;
@end

@interface YTAppViewController : UIViewController
@end

@interface YTRightNavigationButtons : UIView
@end

@interface YTNGWatchMiniBarView : UIView
@end

@interface YTActionSheetDialogViewController : UIViewController
- (UIView *)actionSheetView;
@end

#pragma mark - Configuración

static NSString *const kLGConfigURL = @"https://raw.githubusercontent.com/kenshi241011/YTLite/main/LiquidGlassBar/config.json";
static NSString *const kLGCacheKey = @"LGRemoteConfig";
static NSDictionary *LGConfig;

static NSDictionary *LGDefaults(void) {
    static NSDictionary *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = @{
            @"enabled": @YES,
            @"bar": @YES,
            @"contentBehindBar": @YES,
            @"selectionBubble": @YES,
            @"shrinkOnScroll": @NO,
            @"topButtons": @YES,
            @"miniPlayer": @YES,
            @"sheets": @YES,
            @"barSideInset": @10,
            @"barVerticalInset": @4,
            @"bubbleInset": @4,
            @"shrinkScale": @0.9,
            @"animationDuration": @0.3,
            @"debug": @NO,
            @"scrollEdgeBlur": @NO,
            @"nativeTabBar": @YES,
            @"nativeSideInset": @16
        };
    });
    return defaults;
}

static Class LGGlassClass(void) {
    static Class glassClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ glassClass = NSClassFromString(@"UIGlassEffect"); });
    return glassClass;
}

static id LGValue(NSString *key) {
    id value = LGConfig[key];
    return [value isKindOfClass:[NSNumber class]] ? value : LGDefaults()[key];
}

static BOOL LGOn(NSString *key) {
    return LGGlassClass() && [LGValue(@"enabled") boolValue] && [LGValue(key) boolValue];
}

static CGFloat LGFloat(NSString *key) {
    return [LGValue(key) doubleValue];
}

// Solo guarda números (true/false también son números): evita valores raros que rompan NSUserDefaults.
static NSDictionary *LGSanitize(id json) {
    if (![json isKindOfClass:[NSDictionary class]]) return nil;
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    [(NSDictionary *)json enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        if (![key isKindOfClass:[NSString class]]) return;
        if ([obj isKindOfClass:[NSNumber class]]) clean[key] = obj;
        else if ([key isEqualToString:@"tabTint"] && [obj isKindOfClass:[NSString class]]) clean[key] = obj;
    }];
    return clean;
}

static void LGLoadConfig(void) {
    LGConfig = LGSanitize([[NSUserDefaults standardUserDefaults] objectForKey:kLGCacheKey]) ?: @{};

    NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:kLGConfigURL]
                                             cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                         timeoutInterval:10];
    [[[NSURLSession sharedSession] dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data || ![response isKindOfClass:[NSHTTPURLResponse class]] || [(NSHTTPURLResponse *)response statusCode] != 200) return;
        NSDictionary *config = LGSanitize([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
        if (!config) return;
        [[NSUserDefaults standardUserDefaults] setObject:config forKey:kLGCacheKey];
    }] resume];
}

#pragma mark - Utilidades

static NSInteger const kLGBarTag = 0x4C4701;
static NSInteger const kLGBubbleTag = 0x4C4702;
static NSInteger const kLGTopTag = 0x4C4703;
static NSInteger const kLGMiniTag = 0x4C4704;
static NSInteger const kLGSheetTag = 0x4C4705;
static NSInteger const kLGNativeTag = 0x4C4706;
static const void *kLGOriginalColorKey = &kLGOriginalColorKey;

static __weak YTPivotBarView *gBar;
static void LGKeepBarAboveContent(void);
static BOOL gBarShrunk;

static UIVisualEffectView *LGGlassView(UIView *host, NSInteger tag, BOOL interactive) {
    for (UIView *subview in host.subviews) {
        if (subview.tag == tag && [subview isKindOfClass:[UIVisualEffectView class]]) return (UIVisualEffectView *)subview;
    }

    UIVisualEffect *glass = [[LGGlassClass() alloc] init];
    if (interactive && [glass respondsToSelector:NSSelectorFromString(@"setInteractive:")]) {
        [glass setValue:@YES forKey:@"interactive"];
    }

    UIVisualEffectView *glassView = [[UIVisualEffectView alloc] initWithEffect:glass];
    glassView.tag = tag;
    glassView.userInteractionEnabled = NO;
    glassView.clipsToBounds = YES;
    glassView.layer.cornerCurve = kCACornerCurveContinuous;
    [host insertSubview:glassView atIndex:0];
    return glassView;
}

static void LGRemoveGlass(UIView *host, NSInteger tag) {
    for (UIView *subview in [host.subviews copy]) {
        if (subview.tag == tag) [subview removeFromSuperview];
    }
}

static void LGAnimate(void (^changes)(void)) {
    [UIView animateWithDuration:LGFloat(@"animationDuration")
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:changes
                     completion:nil];
}

static void LGCollectItems(UIView *view, NSMutableArray *items) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:%c(YTPivotBarItemView)]) [items addObject:subview];
        else LGCollectItems(subview, items);
    }
}

static YTPivotBarViewController *LGBarController(UIView *view) {
    UIResponder *responder = view;
    while ((responder = responder.nextResponder)) {
        if ([responder isKindOfClass:%c(YTPivotBarViewController)]) return (YTPivotBarViewController *)responder;
    }
    return nil;
}

static YTPivotBarItemView *LGSelectedItem(YTPivotBarView *bar) {
    NSMutableArray <YTPivotBarItemView *> *items = [NSMutableArray array];
    LGCollectItems(bar, items);

    YTPivotBarViewController *controller = LGBarController(bar);
    NSString *selected = [controller respondsToSelector:@selector(selectedPivotIdentifier)] ? [controller selectedPivotIdentifier] : nil;

    for (YTPivotBarItemView *item in items) {
        if (selected && [item respondsToSelector:@selector(renderer)] && [[item.renderer pivotIdentifier] isEqualToString:selected]) return item;
    }
    for (YTPivotBarItemView *item in items) {
        if ([item respondsToSelector:@selector(navigationButton)] && item.navigationButton.isSelected) return item;
    }
    return nil;
}

#pragma mark - Barra inferior

static void LGUpdateBubble(YTPivotBarView *bar, BOOL animated) {
    UIVisualEffectView *capsule = nil;
    for (UIView *subview in bar.subviews) {
        if (subview.tag == kLGBarTag) capsule = (UIVisualEffectView *)subview;
    }
    if (!capsule) return;

    if (!LGOn(@"selectionBubble")) {
        LGRemoveGlass(capsule.contentView, kLGBubbleTag);
        return;
    }

    YTPivotBarItemView *item = LGSelectedItem(bar);
    UIVisualEffectView *bubble = LGGlassView(capsule.contentView, kLGBubbleTag, YES);
    if (!item) {
        bubble.hidden = YES;
        return;
    }

    CGFloat inset = LGFloat(@"bubbleInset");
    CGRect itemFrame = [item convertRect:item.bounds toView:capsule.contentView];
    CGRect frame = CGRectMake(MAX(CGRectGetMinX(itemFrame), inset), inset,
                              CGRectGetWidth(itemFrame), CGRectGetHeight(capsule.bounds) - inset * 2);
    frame.size.width = MIN(CGRectGetWidth(frame), CGRectGetWidth(capsule.bounds) - inset - CGRectGetMinX(frame));
    if (CGRectGetWidth(frame) <= 0 || CGRectGetHeight(frame) <= 0) return;

    void (^apply)(void) = ^{
        bubble.frame = frame;
        bubble.layer.cornerRadius = CGRectGetHeight(frame) / 2;
    };

    if (animated && !bubble.hidden && !CGRectIsEmpty(bubble.frame)) LGAnimate(apply);
    else apply();
    bubble.hidden = NO;
}

// YouTube no pinta la barra con su propio color sino con vistas internas (o la vista que la contiene).
// Se vuelven transparentes las que cubren casi toda la barra, para que se vea el vidrio.
static void LGClearBarBackgrounds(YTPivotBarView *bar) {
    CGSize barSize = bar.bounds.size;
    NSMutableArray <UIView *> *stack = [bar.subviews mutableCopy];
    while (stack.count) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if (view.tag == kLGBarTag || view.tag == kLGNativeTag || [view isKindOfClass:%c(YTPivotBarItemView)]) continue;

        CGRect frame = [view convertRect:view.bounds toView:bar];
        // En algunas pestañas (como "Tú") el fondo de YouTube es más angosto que la barra: basta con que cubra la mitad.
        BOOL coversBar = CGRectGetWidth(frame) >= barSize.width * 0.5 && CGRectGetHeight(frame) >= barSize.height * 0.6;
        if (coversBar) {
            if ([view isKindOfClass:[UIVisualEffectView class]]) view.hidden = YES;
            else if (view.backgroundColor != [UIColor clearColor] || view.layer.backgroundColor) {
                view.backgroundColor = [UIColor clearColor];
                view.layer.backgroundColor = nil;
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }

    // Contenedores de la barra con casi el mismo tamaño (por ejemplo, barra + zona de la rayita de inicio).
    UIView *ancestor = bar.superview;
    for (NSInteger level = 0; ancestor && level < 3; level++, ancestor = ancestor.superview) {
        CGSize size = ancestor.bounds.size;
        if (fabs(size.width - barSize.width) > 2 || size.height > barSize.height + 100) break;
        if (ancestor.backgroundColor != [UIColor clearColor]) ancestor.backgroundColor = [UIColor clearColor];
        ancestor.layer.backgroundColor = nil;
    }
}

#pragma mark - Diagnóstico

static void LGDumpView(UIView *view, NSInteger depth, NSMutableString *out) {
    if (depth > 6) return;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [view.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
    NSString *indent = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
    [out appendFormat:@"%@%@ %@ bg=%.2f,%.2f,%.2f,%.2f%@ alpha=%.2f%@%@\n", indent, NSStringFromClass(view.class),
        NSStringFromCGRect(view.frame), r, g, b, a, view.layer.backgroundColor ? @" layerBG" : @"", view.alpha,
        view.hidden ? @" OCULTA" : @"", view.layer.sublayers.count > view.subviews.count ? @" +capas" : @""];
    for (UIView *subview in view.subviews) LGDumpView(subview, depth + 1, out);
}

// Con "debug": true en config.json, copia la estructura de la barra al portapapeles y avisa,
// para pegarla en un chat y poder ajustar el tweak sin adivinar.
static void LGDebugDump(YTPivotBarView *bar) {
    static BOOL done;
    if (done || ![LGValue(@"debug") boolValue] || !bar.window) return;
    done = YES;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSMutableString *out = [NSMutableString stringWithString:@"LiquidGlassBar diagnóstico\nContenedores:\n"];
        UIView *ancestor = bar.superview;
        for (NSInteger i = 0; ancestor && i < 5; i++, ancestor = ancestor.superview) {
            CGFloat r = 0, g = 0, b = 0, a = 0;
            [ancestor.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
            [out appendFormat:@"  %@ %@ bg=%.2f,%.2f,%.2f,%.2f hijos=%lu\n", NSStringFromClass(ancestor.class),
                NSStringFromCGRect(ancestor.frame), r, g, b, a, (unsigned long)ancestor.subviews.count];
        }
        [out appendString:@"Barra:\n"];
        LGDumpView(bar, 0, out);
        [UIPasteboard generalPasteboard].string = out;

        UIViewController *top = bar.window.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"LiquidGlassBar"
            message:@"Copié la estructura de la barra. Pégala en WhatsApp y envíala." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    });
}

static void LGSetBarShrunk(BOOL shrunk) {
    YTPivotBarView *bar = gBar;
    if (!bar || gBarShrunk == shrunk) return;
    gBarShrunk = shrunk;

    CGFloat scale = shrunk ? LGFloat(@"shrinkScale") : 1;
    // Se encoge hacia abajo (anclado al borde inferior). Con transform, no con el alto, para no romper los toques.
    CGFloat offset = (1 - scale) * CGRectGetHeight(bar.bounds) / 2;
    LGAnimate(^{
        bar.transform = shrunk ? CGAffineTransformScale(CGAffineTransformMakeTranslation(0, offset), scale, scale) : CGAffineTransformIdentity;
    });
}

#pragma mark - Barra nativa de iOS 26 (UITabBar)

// La misma barra de pestañas que usan las apps de Apple (y Expo): iOS dibuja el vidrio y la animación líquida.
// Los botones de YouTube quedan invisibles debajo y se pulsan por código al elegir una pestaña.

static const void *kLGItemIdKey = &kLGItemIdKey;
static BOOL gNativeActive;
static const void *kLGIdsKey = &kLGIdsKey;

static NSString *LGIdentifier(YTPivotBarItemView *item) {
    NSString *identifier = [item respondsToSelector:@selector(renderer)] ? [item.renderer pivotIdentifier] : nil;
    return identifier ?: @"";
}

static NSDictionary *LGSymbolMap(void) {
    return @{
        @"FEwhat_to_watch": @"house",
        @"FEshorts": @"play.rectangle.on.rectangle",
        @"FEsubscriptions": @"play.square.stack",
        @"FElibrary": @"person.crop.circle",
        @"FEyou": @"person.crop.circle",
        @"FEexplore": @"safari",
        @"FEuploads": @"plus.circle"
    };
}

static UIImage *LGSymbol(NSString *identifier, BOOL selected) {
    NSString *name = LGSymbolMap()[identifier] ?: @"circle";
    UIImage *image = selected ? [UIImage systemImageNamed:[name stringByAppendingString:@".fill"]] : nil;
    return image ?: [UIImage systemImageNamed:name];
}

static NSString *LGTitle(YTPivotBarItemView *item, NSString *identifier) {
    NSString *title = [item respondsToSelector:@selector(navigationButton)] ? item.navigationButton.currentTitle : nil;
    if (title.length) return title;
    NSDictionary *fallback = @{
        @"FEwhat_to_watch": @"Principal", @"FEshorts": @"Shorts", @"FEsubscriptions": @"Suscripciones",
        @"FElibrary": @"Tú", @"FEyou": @"Tú", @"FEexplore": @"Explorar", @"FEuploads": @"Subir"
    };
    return fallback[identifier] ?: @"";
}

static UIColor *LGTint(void) {
    NSString *hex = [LGConfig[@"tabTint"] isKindOfClass:[NSString class]] ? LGConfig[@"tabTint"] : @"FF0033";
    hex = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    unsigned int value = 0;
    if (hex.length != 6 || ![[NSScanner scannerWithString:hex] scanHexInt:&value]) value = 0xFF0033;
    return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0 green:((value >> 8) & 0xFF) / 255.0 blue:(value & 0xFF) / 255.0 alpha:1];
}

// Busca la foto de perfil dentro del botón original de "Tú": la imagen de mayor resolución.
static UIImage *LGFindAvatar(UIView *root) {
    UIImage *best = nil;
    CGFloat bestPixels = 0;
    NSMutableArray <UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        UIImage *image = nil;
        if ([view isKindOfClass:[UIImageView class]]) image = ((UIImageView *)view).image;
        else if ([view isKindOfClass:[UIButton class]]) image = ((UIButton *)view).currentImage;
        CGFloat pixels = image.size.width * image.scale;
        if (image && image.renderingMode != UIImageRenderingModeAlwaysTemplate && pixels > bestPixels) {
            best = image;
            bestPixels = pixels;
        }
        [stack addObjectsFromArray:view.subviews];
    }
    return bestPixels >= 40 ? best : nil;
}

static UIImage *LGCircleImage(UIImage *image, UIColor *ring) {
    CGFloat size = 26;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size)];
    UIImage *result = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGRect rect = CGRectMake(0, 0, size, size);
        CGRect photo = ring ? CGRectInset(rect, 2.5, 2.5) : rect;
        if (ring) {
            [ring setStroke];
            UIBezierPath *border = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(rect, 0.75, 0.75)];
            border.lineWidth = 1.5;
            [border stroke];
        }
        [[UIBezierPath bezierPathWithOvalInRect:photo] addClip];
        [image drawInRect:photo];
    }];
    return [result imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

static const void *kLGAvatarKey = &kLGAvatarKey;

static void LGUpdateAvatar(UITabBar *tabBar, NSArray <YTPivotBarItemView *> *ytItems) {
    for (YTPivotBarItemView *item in ytItems) {
        NSString *identifier = LGIdentifier(item);
        if (![identifier isEqualToString:@"FElibrary"] && ![identifier isEqualToString:@"FEyou"]) continue;

        UIImage *avatar = LGFindAvatar(item);
        if (!avatar) return;
        for (UITabBarItem *tabItem in tabBar.items) {
            if (![objc_getAssociatedObject(tabItem, kLGItemIdKey) isEqualToString:identifier]) continue;
            if (objc_getAssociatedObject(tabItem, kLGAvatarKey) == avatar) return;
            objc_setAssociatedObject(tabItem, kLGAvatarKey, avatar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            tabItem.image = LGCircleImage(avatar, nil);
            tabItem.selectedImage = LGCircleImage(avatar, LGTint());
        }
        return;
    }
}

static NSArray <YTPivotBarItemView *> *LGSortedItems(YTPivotBarView *bar) {
    NSMutableArray <YTPivotBarItemView *> *all = [NSMutableArray array];
    LGCollectItems(bar, all);

    // YouTube guarda pestañas escondidas: solo se usan las conocidas, visibles y dentro de la barra, sin repetir.
    NSMutableArray <YTPivotBarItemView *> *items = [NSMutableArray array];
    NSMutableSet <NSString *> *seen = [NSMutableSet set];
    for (YTPivotBarItemView *item in all) {
        NSString *identifier = LGIdentifier(item);
        if (!LGSymbolMap()[identifier] || [seen containsObject:identifier]) continue;

        BOOL hidden = NO;
        for (UIView *view = item; view && view != bar; view = view.superview) {
            if (view.hidden) { hidden = YES; break; }
        }
        CGRect frame = [item convertRect:item.bounds toView:bar];
        if (hidden || CGRectGetWidth(frame) < 1 || !CGRectIntersectsRect(CGRectInset(bar.bounds, -1, -1), frame)) continue;

        [seen addObject:identifier];
        [items addObject:item];
    }
    [items sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertPoint:CGPointZero toView:bar].x, xb = [b convertPoint:CGPointZero toView:bar].x;
        return xa < xb ? NSOrderedAscending : (xa > xb ? NSOrderedDescending : NSOrderedSame);
    }];
    return items;
}

@interface LGTabBarDelegate : NSObject <UITabBarDelegate>
@property (nonatomic, weak) YTPivotBarView *bar;
@end

@implementation LGTabBarDelegate
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)tabItem {
    NSString *identifier = objc_getAssociatedObject(tabItem, kLGItemIdKey);
    YTPivotBarView *bar = self.bar;
    if (!identifier || !bar) return;

    // Cambia de pestaña con el mismo método que YouTube Plus usa para la pestaña de inicio.
    YTPivotBarViewController *controller = LGBarController(bar);
    if ([controller respondsToSelector:@selector(selectItemWithPivotIdentifier:)]) {
        [controller selectItemWithPivotIdentifier:identifier];
        return;
    }
    // Respaldo: pulsar el botón original de YouTube.
    for (YTPivotBarItemView *item in LGSortedItems(bar)) {
        if ([LGIdentifier(item) isEqualToString:identifier] && [item respondsToSelector:@selector(navigationButton)] && item.navigationButton) {
            [item.navigationButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            return;
        }
    }
}
@end

static LGTabBarDelegate *LGSharedDelegate(void) {
    static LGTabBarDelegate *delegate;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ delegate = [LGTabBarDelegate new]; });
    return delegate;
}

static UITabBar *LGNativeBar(YTPivotBarView *bar) {
    for (UIView *subview in bar.subviews) {
        if (subview.tag == kLGNativeTag && [subview isKindOfClass:[UITabBar class]]) return (UITabBar *)subview;
    }
    return nil;
}

static void LGSyncNativeSelection(YTPivotBarView *bar) {
    UITabBar *tabBar = LGNativeBar(bar);
    if (!tabBar) return;

    YTPivotBarViewController *controller = LGBarController(bar);
    NSString *selected = [controller respondsToSelector:@selector(selectedPivotIdentifier)] ? [controller selectedPivotIdentifier] : nil;
    if (!selected) {
        for (YTPivotBarItemView *item in LGSortedItems(bar)) {
            if ([item respondsToSelector:@selector(navigationButton)] && item.navigationButton.isSelected) selected = LGIdentifier(item);
        }
    }
    for (UITabBarItem *tabItem in tabBar.items) {
        if ([objc_getAssociatedObject(tabItem, kLGItemIdKey) isEqualToString:selected] && tabBar.selectedItem != tabItem) {
            tabBar.selectedItem = tabItem;
        }
    }
}

// Devuelve YES si la barra nativa está activa (y ya se colocó).
static BOOL LGUpdateNativeBar(YTPivotBarView *bar) {
    UITabBar *tabBar = LGNativeBar(bar);
    NSArray <YTPivotBarItemView *> *ytItems = LGSortedItems(bar);

    if (!LGOn(@"nativeTabBar") || ytItems.count == 0) {
        if (tabBar) {
            [tabBar removeFromSuperview];
            gNativeActive = NO;
            NSMutableArray <YTPivotBarItemView *> *all = [NSMutableArray array];
            LGCollectItems(bar, all);
            for (YTPivotBarItemView *item in all) item.alpha = 1;
        }
        return NO;
    }

    if (!tabBar) {
        tabBar = [[UITabBar alloc] initWithFrame:bar.bounds];
        tabBar.tag = kLGNativeTag;
        tabBar.delegate = LGSharedDelegate();
        [bar addSubview:tabBar];
    }
    LGSharedDelegate().bar = bar;

    NSMutableArray <NSString *> *ids = [NSMutableArray array];
    for (YTPivotBarItemView *item in ytItems) [ids addObject:LGIdentifier(item)];
    if (![objc_getAssociatedObject(tabBar, kLGIdsKey) isEqualToArray:ids]) {
        NSMutableArray <UITabBarItem *> *tabItems = [NSMutableArray array];
        for (NSUInteger i = 0; i < ytItems.count; i++) {
            UITabBarItem *tabItem = [[UITabBarItem alloc] initWithTitle:LGTitle(ytItems[i], ids[i])
                                                                  image:LGSymbol(ids[i], NO)
                                                          selectedImage:LGSymbol(ids[i], YES)];
            objc_setAssociatedObject(tabItem, kLGItemIdKey, ids[i], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [tabItems addObject:tabItem];
        }
        [tabBar setItems:tabItems animated:NO];
        objc_setAssociatedObject(tabBar, kLGIdsKey, [ids copy], OBJC_ASSOCIATION_COPY_NONATOMIC);
    }

    gNativeActive = YES;
    NSMutableArray <YTPivotBarItemView *> *allItems = [NSMutableArray array];
    LGCollectItems(bar, allItems);
    for (YTPivotBarItemView *item in allItems) item.alpha = 0;
    tabBar.tintColor = LGTint();
    LGUpdateAvatar(tabBar, ytItems);

    // 4) Barra flotante con márgenes a los lados, como la de las apps de Apple.
    CGFloat inset = LGFloat(@"nativeSideInset");
    tabBar.frame = CGRectMake(inset, 0, MAX(0, CGRectGetWidth(bar.bounds) - inset * 2), CGRectGetHeight(bar.bounds));
    if (bar.subviews.lastObject != tabBar) [bar bringSubviewToFront:tabBar];
    LGSyncNativeSelection(bar);
    return YES;
}

%hook YTPivotBarView

// Guarda el color original de YouTube y lo deja transparente mientras el vidrio esté activo.
- (void)setBackgroundColor:(UIColor *)color {
    if (color && color != [UIColor clearColor]) {
        objc_setAssociatedObject(self, kLGOriginalColorKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    %orig(LGOn(@"bar") ? [UIColor clearColor] : color);
}

- (void)layoutSubviews {
    %orig;
    gBar = self;

    if (!LGOn(@"bar")) {
        LGRemoveGlass(self, kLGBarTag);
        UIColor *original = objc_getAssociatedObject(self, kLGOriginalColorKey);
        if (original && self.backgroundColor == [UIColor clearColor]) self.backgroundColor = original;
        return;
    }

    if (self.backgroundColor != [UIColor clearColor]) self.backgroundColor = [UIColor clearColor];
    LGClearBarBackgrounds(self);
    LGDebugDump(self);

    if (LGUpdateNativeBar(self)) {
        LGRemoveGlass(self, kLGBarTag);
        return;
    }

    UIVisualEffectView *capsule = LGGlassView(self, kLGBarTag, NO);
    if (self.subviews.firstObject != capsule) [self sendSubviewToBack:capsule];

    // Cápsula flotante: deja libre la zona del indicador de inicio y separa la barra de los bordes.
    CGFloat contentHeight = CGRectGetHeight(self.bounds) - self.safeAreaInsets.bottom;
    CGRect frame = CGRectInset(CGRectMake(0, 0, CGRectGetWidth(self.bounds), contentHeight),
                               LGFloat(@"barSideInset"), LGFloat(@"barVerticalInset"));
    if (CGRectGetHeight(frame) <= 0 || CGRectGetWidth(frame) <= 0) return;

    capsule.frame = frame;
    capsule.layer.cornerRadius = CGRectGetHeight(frame) / 2;
    LGUpdateBubble(self, NO);
}

%end

%hook YTPivotBarItemView
- (void)setAlpha:(CGFloat)alpha {
    %orig(gNativeActive ? 0 : alpha);
}
%end

%hook YTPivotBarViewController

- (void)setSelectedPivotIdentifier:(NSString *)identifier {
    %orig;
    if (!LGOn(@"bar")) return;
    YTPivotBarView *bar = [self respondsToSelector:@selector(pivotBarView)] ? [self pivotBarView] : gBar;
    if (!bar) return;
    dispatch_async(dispatch_get_main_queue(), ^{ LGKeepBarAboveContent(); });
    if (LGNativeBar(bar)) LGSyncNativeSelection(bar);
    else LGUpdateBubble(bar, YES);
}

%end

#pragma mark - Contenido por detrás de la barra

static __weak UIView *gBarContainer;
static __weak UIView *gBarLevel;

// Vistas que sí deben quedar por encima de la barra (reproductor, mini reproductor, menús, avisos).
static BOOL LGIsOverlayView(UIView *view) {
    NSArray *keys = @[@"Watch", @"Player", @"MiniBar", @"Overlay", @"Engagement", @"Sheet", @"Dialog", @"Alert", @"Toast", @"Snackbar", @"Popover", @"Panel"];
    NSString *viewName = NSStringFromClass(view.class);
    NSString *ownerName = [view.nextResponder isKindOfClass:[UIViewController class]] ? NSStringFromClass(view.nextResponder.class) : @"";
    for (NSString *key in keys) {
        if ([viewName rangeOfString:key].location != NSNotFound || [ownerName rangeOfString:key].location != NSNotFound) return YES;
    }
    return NO;
}

// Al cambiar de pestaña YouTube pone la pantalla nueva encima de la barra: la barra se vuelve a subir,
// pero solo por encima del contenido, nunca por encima del reproductor ni de los menús.
static void LGKeepBarAboveContent(void) {
    UIView *container = gBarContainer, *level = gBarLevel;
    if (!container || !level || level.superview != container) return;

    NSArray <UIView *> *subviews = container.subviews;
    NSUInteger levelIndex = [subviews indexOfObject:level];
    UIView *topContent = nil;
    for (NSUInteger i = levelIndex + 1; i < subviews.count; i++) {
        UIView *view = subviews[i];
        if (view.hidden || LGIsOverlayView(view)) continue;
        BOOL contentLike = CGRectGetWidth(view.frame) >= CGRectGetWidth(container.bounds) - 1 && CGRectGetHeight(view.frame) > 200;
        if (contentLike && CGRectIntersectsRect(view.frame, level.frame)) topContent = view;
    }
    if (topContent) [container insertSubview:level aboveSubview:topContent];
}

%hook UIView
- (void)didAddSubview:(UIView *)subview {
    %orig;
    if (self == gBarContainer && subview != gBarLevel) {
        dispatch_async(dispatch_get_main_queue(), ^{ LGKeepBarAboveContent(); });
    }
}
%end

%hook YTAppViewController

- (void)viewDidLayoutSubviews {
    %orig;

    YTPivotBarView *bar = gBar;
    if (!LGOn(@"bar") || !LGOn(@"contentBehindBar") || !bar || bar.hidden || !bar.window) return;
    LGKeepBarAboveContent();

    // Sube desde la barra hasta encontrar la vista de contenido que termina justo encima de ella,
    // la estira hasta el borde inferior de la pantalla y deja la barra por encima.
    UIView *level = bar;
    while (level.superview && level.superview != self.view.superview) {
        UIView *container = level.superview;
        CGFloat barTop = CGRectGetMinY(level.frame);

        for (UIView *sibling in container.subviews) {
            if (sibling == level || sibling.hidden) continue;
            CGRect frame = sibling.frame;
            BOOL touchesBar = fabs(CGRectGetMaxY(frame) - barTop) < 1.5;
            BOOL isContent = CGRectGetHeight(frame) > 200 && CGRectGetWidth(frame) >= CGRectGetWidth(container.bounds) - 1;
            if (!touchesBar || !isContent) continue;

            CGFloat extra = CGRectGetMaxY(container.bounds) - CGRectGetMaxY(frame);
            frame.size.height += extra;
            sibling.frame = frame;
            gBarContainer = container;
            gBarLevel = level;
            if (!LGIsOverlayView(sibling)) [container insertSubview:level aboveSubview:sibling];
            LGKeepBarAboveContent();

            // Margen para que lo último de las listas no quede tapado por la barra.
            UIResponder *owner = sibling.nextResponder;
            if ([owner isKindOfClass:[UIViewController class]]) {
                UIViewController *ownerVC = (UIViewController *)owner;
                CGFloat needed = MAX(0, extra - self.view.safeAreaInsets.bottom);
                UIEdgeInsets insets = ownerVC.additionalSafeAreaInsets;
                if (fabs(insets.bottom - needed) > 0.5) {
                    insets.bottom = needed;
                    ownerVC.additionalSafeAreaInsets = insets;
                }
            }
            return;
        }

        if (container == self.view) return;
        level = container;
    }
}

%end

#pragma mark - Encoger la barra al bajar

%hook UIScrollView

// iOS 26 pone un desenfoque automático en el borde inferior de las listas que tapa la cápsula.
// Se apaga salvo que config.json pida "scrollEdgeBlur": true.
- (void)didMoveToWindow {
    %orig;
    if (!self.window || !LGOn(@"bar") || [LGValue(@"scrollEdgeBlur") boolValue]) return;
    if ([self respondsToSelector:NSSelectorFromString(@"bottomEdgeEffect")]) {
        id effect = [self valueForKey:@"bottomEdgeEffect"];
        if ([effect respondsToSelector:NSSelectorFromString(@"setHidden:")]) [effect setValue:@YES forKey:@"hidden"];
    }
}

- (void)setContentOffset:(CGPoint)offset {
    CGFloat previous = self.contentOffset.y;
    %orig;

    if (!LGOn(@"bar") || !LGOn(@"shrinkOnScroll") || !gBar) return;
    if (!(self.isTracking || self.isDecelerating) || CGRectGetHeight(self.bounds) < 300) return;
    if (self.contentSize.height <= CGRectGetHeight(self.bounds)) return;

    static CGFloat accumulated = 0;
    CGFloat delta = offset.y - previous;
    if ((delta > 0) != (accumulated > 0)) accumulated = 0;
    accumulated += delta;

    CGFloat top = -self.adjustedContentInset.top;
    if (offset.y <= top + 10) LGSetBarShrunk(NO);
    else if (accumulated > 30) LGSetBarShrunk(YES);
    else if (accumulated < -30) LGSetBarShrunk(NO);
}

%end

#pragma mark - Resto de la interfaz

// Botones de arriba (buscar, notificaciones, transmitir) dentro de una cápsula de vidrio.
%hook YTRightNavigationButtons

- (void)layoutSubviews {
    %orig;
    if (!LGOn(@"topButtons")) {
        LGRemoveGlass(self, kLGTopTag);
        return;
    }

    UIVisualEffectView *capsule = LGGlassView(self, kLGTopTag, NO);
    if (self.subviews.firstObject != capsule) [self sendSubviewToBack:capsule];

    CGFloat height = MIN(CGRectGetHeight(self.bounds) - 4, 44);
    CGRect frame = CGRectMake(0, (CGRectGetHeight(self.bounds) - height) / 2, CGRectGetWidth(self.bounds), height);
    if (CGRectGetHeight(frame) <= 0 || CGRectGetWidth(frame) <= 0) return;

    capsule.frame = frame;
    capsule.layer.cornerRadius = height / 2;
}

%end

// Mini reproductor con fondo de vidrio.
%hook YTNGWatchMiniBarView

- (void)layoutSubviews {
    %orig;
    if (!LGOn(@"miniPlayer")) {
        LGRemoveGlass(self, kLGMiniTag);
        return;
    }

    self.backgroundColor = [UIColor clearColor];
    UIVisualEffectView *glass = LGGlassView(self, kLGMiniTag, NO);
    if (self.subviews.firstObject != glass) [self sendSubviewToBack:glass];
    glass.frame = self.bounds;
}

%end

// Menús que salen desde abajo (los tres puntitos, compartir...) con fondo de vidrio.
%hook YTActionSheetDialogViewController

- (void)viewDidLayoutSubviews {
    %orig;
    if (![self respondsToSelector:@selector(actionSheetView)]) return;
    UIView *sheet = [self actionSheetView];
    if (!sheet) return;

    if (!LGOn(@"sheets")) {
        LGRemoveGlass(sheet, kLGSheetTag);
        return;
    }

    sheet.backgroundColor = [UIColor clearColor];
    UIVisualEffectView *glass = LGGlassView(sheet, kLGSheetTag, NO);
    if (sheet.subviews.firstObject != glass) [sheet sendSubviewToBack:glass];
    glass.frame = sheet.bounds;
    glass.layer.cornerRadius = MAX(sheet.layer.cornerRadius, 24);
}

%end

%ctor {
    LGLoadConfig();
}
