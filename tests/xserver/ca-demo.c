/* Draws a picture with component-alpha composites and writes it as PPM to stdout.
 * Background: white/light-blue stripes. Mask: red ramps left->right, green top->bottom, blue constant.
 * Rows: ops Over, Add, OutReverse, Src.  Columns: red source, dark blue source, half-transparent green source. */
#include <stdio.h>
#include <X11/Xlib.h>
#include <X11/extensions/Xrender.h>
#define SQ 120
#define GAP 10
int main(void) {
    Display *d = XOpenDisplay(NULL); int s = DefaultScreen(d);
    int W = 3 * SQ + 4 * GAP, H = 4 * SQ + 5 * GAP;
    Window w = XCreateSimpleWindow(d, RootWindow(d, s), 0, 0, W, H, 0, 0, 0); XMapWindow(d, w); XSync(d, False);
    XRenderPictFormat *argb = XRenderFindStandardFormat(d, PictStandardARGB32), *rgb = XRenderFindStandardFormat(d, PictStandardRGB24);
    Pixmap dp = XCreatePixmap(d, w, W, H, 24); Picture dst = XRenderCreatePicture(d, dp, rgb, 0, NULL);
    XRenderColor white = {0xffff,0xffff,0xffff,0xffff}, stripe = {0xb000,0xd000,0xffff,0xffff};
    XRenderFillRectangle(d, PictOpSrc, dst, &white, 0, 0, W, H);
    for (int x = 0; x < W; x += 20) XRenderFillRectangle(d, PictOpSrc, dst, &stripe, x, 0, 10, H);
    /* mask: per-pixel component alpha ramps, drawn as 1px rectangles */
    Pixmap mp = XCreatePixmap(d, w, SQ, SQ, 32); Picture mask = XRenderCreatePicture(d, mp, argb, 0, NULL);
    for (int y = 0; y < SQ; y += 4) for (int x = 0; x < SQ; x += 4) {
        XRenderColor c = { (unsigned short)(x * 0xffff / SQ), (unsigned short)(y * 0xffff / SQ), 0x6000, 0xffff };
        XRenderFillRectangle(d, PictOpSrc, mask, &c, x, y, 4, 4);
    }
    XRenderPictureAttributes pa = { .component_alpha = True }; XRenderChangePicture(d, mask, CPComponentAlpha, &pa);
    XRenderColor srcc[3] = { {0xffff,0,0,0xffff}, {0,0,0x8000,0xffff}, {0,0x8000,0,0x8000} };
    int ops[4] = { PictOpOver, PictOpAdd, PictOpOutReverse, PictOpSrc };
    for (int r = 0; r < 4; r++) for (int c = 0; c < 3; c++) {
        Picture src = XRenderCreateSolidFill(d, &srcc[c]);
        XRenderComposite(d, ops[r], src, mask, dst, 0, 0, 0, 0, GAP + c * (SQ + GAP), GAP + r * (SQ + GAP), SQ, SQ);
        XRenderFreePicture(d, src);
    }
    XSync(d, False);
    XImage *im = XGetImage(d, dp, 0, 0, W, H, AllPlanes, ZPixmap);
    printf("P6\n%d %d\n255\n", W, H);
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        unsigned long p = XGetPixel(im, x, y); putchar((p >> 16) & 255); putchar((p >> 8) & 255); putchar(p & 255);
    }
    return 0;
}
