#import <UIKit/UIKit.h>

// LiquidGlassBar: barra inferior de YouTube con estilo Liquid Glass.
// Solo actúa en iOS 26 o superior (donde existe UIGlassEffect); en versiones anteriores no cambia nada.
// UIGlassEffect se busca en tiempo de ejecución porque el SDK con el que se compila (16.5) no lo trae.

@interface YTPivotBarView : UIView
@end

static NSInteger const kLGGlassTag = 0x4C47;

static Class LGGlassClass(void) {
    static Class glassClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ glassClass = NSClassFromString(@"UIGlassEffect"); });
    return glassClass;
}

%hook YTPivotBarView

// YouTube pinta la barra con un color sólido: lo dejamos transparente para que se vea el vidrio.
- (void)setBackgroundColor:(UIColor *)color {
    %orig(LGGlassClass() ? [UIColor clearColor] : color);
}

- (void)layoutSubviews {
    %orig;

    Class glassClass = LGGlassClass();
    if (!glassClass) return;

    if (self.backgroundColor != [UIColor clearColor]) self.backgroundColor = [UIColor clearColor];

    UIVisualEffectView *glassView = (UIVisualEffectView *)[self viewWithTag:kLGGlassTag];
    if (!glassView) {
        UIVisualEffect *glass = [[glassClass alloc] init];
        if ([glass respondsToSelector:NSSelectorFromString(@"setInteractive:")]) {
            [glass setValue:@YES forKey:@"interactive"];
        }

        glassView = [[UIVisualEffectView alloc] initWithEffect:glass];
        glassView.tag = kLGGlassTag;
        glassView.userInteractionEnabled = NO;
        glassView.clipsToBounds = YES;
        glassView.layer.cornerCurve = kCACornerCurveContinuous;
        [self insertSubview:glassView atIndex:0];
    } else if (self.subviews.firstObject != glassView) {
        [self sendSubviewToBack:glassView];
    }

    // Cápsula flotante: deja libre la zona del indicador de inicio y separa la barra de los bordes.
    CGFloat contentHeight = CGRectGetHeight(self.bounds) - self.safeAreaInsets.bottom;
    CGRect frame = CGRectInset(CGRectMake(0, 0, CGRectGetWidth(self.bounds), contentHeight), 10, 4);
    if (CGRectGetHeight(frame) <= 0) return;

    glassView.frame = frame;
    glassView.layer.cornerRadius = CGRectGetHeight(frame) / 2;
}

%end
