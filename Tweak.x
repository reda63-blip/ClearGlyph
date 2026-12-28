#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static BOOL enabled;
static CGFloat glyphAlpha, intensity, glassAlpha;
static NSString *hex;
static char cacheKey;

static CGFloat clampf_(CGFloat v, CGFloat lo, CGFloat hi) { return MIN(MAX(v, lo), hi); }

static UIImage *glassify(UIImage *src) {
    size_t w = CGImageGetWidth(src.CGImage), h = CGImageGetHeight(src.CGImage);
    if (w < 20 || h < 20) return src;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, w * 4, cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return src;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), src.CGImage);
    uint8_t *px = (uint8_t *)CGBitmapContextGetData(ctx);

    unsigned tint = 0;
    NSString *clean = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    BOOL useTint = clean.length == 6 && [[NSScanner scannerWithString:clean] scanHexInt:&tint];

    // Background color of each row, sampled near both edges (handles gradients)
    CGFloat *bg = (CGFloat *)calloc(h * 3, sizeof(CGFloat));
    size_t xs[2] = { (size_t)(w * 0.05), (size_t)(w * 0.95) - 1 };
    for (size_t y = 0; y < h; y++) {
        size_t sy = (size_t)clampf_(y, h * 0.2, h * 0.8);
        for (int s = 0; s < 2; s++) {
            uint8_t *p = px + (sy * w + xs[s]) * 4;
            CGFloat a = MAX(p[3], 1) / 255.0;
            for (int c = 0; c < 3; c++) bg[y * 3 + c] += MIN(p[c] / a, 255) / 2;
        }
    }

    for (size_t y = 0; y < h; y++) {
        CGFloat *b = bg + y * 3;
        CGFloat bSpread = MAX(b[0], MAX(b[1], b[2])) - MIN(b[0], MIN(b[1], b[2]));
        CGFloat bLum = 0.299 * b[0] + 0.587 * b[1] + 0.114 * b[2];
        for (size_t x = 0; x < w; x++) {
            uint8_t *p = px + (y * w + x) * 4;
            CGFloat mask = p[3] / 255.0;
            if (mask == 0) continue;
            CGFloat col[3], dist = 0;
            for (int c = 0; c < 3; c++) {
                col[c] = MIN(p[c] / mask, 255);
                dist += (col[c] - b[c]) * (col[c] - b[c]);
            }
            CGFloat ga = clampf_((sqrt(dist) - 30) / 60, 0, 1) * glyphAlpha;

            if (useTint) {
                col[0] = (tint >> 16) & 255;
                col[1] = (tint >> 8) & 255;
                col[2] = tint & 255;
            } else {
                CGFloat spread = MAX(col[0], MAX(col[1], col[2])) - MIN(col[0], MIN(col[1], col[2]));
                CGFloat lum = 0.299 * col[0] + 0.587 * col[1] + 0.114 * col[2];
                // White glyph on a colored icon takes the icon's color
                if (bSpread > 80 && spread < bSpread && lum > bLum - 10) {
                    for (int c = 0; c < 3; c++) col[c] = b[c];
                    lum = bLum;
                }
                for (int c = 0; c < 3; c++) col[c] = clampf_(lum + (col[c] - lum) * intensity, 0, 255);
            }

            CGFloat rest = glassAlpha * (1 - ga);
            for (int c = 0; c < 3; c++) p[c] = (uint8_t)((col[c] * ga + 255 * rest) * mask);
            p[3] = (uint8_t)((ga + rest) * mask * 255);
        }
    }
    free(bg);

    CGImageRef cg = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    UIImage *mid = [UIImage imageWithCGImage:cg scale:src.scale orientation:src.imageOrientation];
    CGImageRelease(cg);

    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = src.scale;
    f.opaque = NO;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:mid.size format:f];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        [mid drawAtPoint:CGPointZero];
        CGRect rect = CGRectInset(CGRectMake(0, 0, mid.size.width, mid.size.height), 0.5, 0.5);
        UIBezierPath *rim = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:rect.size.width * 0.225];
        [[UIColor colorWithWhite:1 alpha:0.35] setStroke];
        [rim stroke];
    }];
}

%hook SBIconImageView
- (UIImage *)contentsImage {
    UIImage *orig = %orig;
    if (!enabled || !orig.CGImage) return orig;
    UIImage *done = objc_getAssociatedObject(orig, &cacheKey);
    if (!done) {
        done = glassify(orig);
        objc_setAssociatedObject(orig, &cacheKey, done, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return done;
}
%end

%ctor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:@"com.example.clearglyph"];
    [d registerDefaults:@{@"enabled": @YES, @"opacity": @1.0, @"intensity": @1.0, @"glass": @0.18, @"hex": @""}];
    enabled = [d boolForKey:@"enabled"];
    glyphAlpha = [d doubleForKey:@"opacity"];
    intensity = [d doubleForKey:@"intensity"];
    glassAlpha = [d doubleForKey:@"glass"];
    hex = [d stringForKey:@"hex"];
}