/* Exercise glamor's three paths that need fragment outputs:
 *  1. grey antialiased glyphs   -> composite_glyphs, alpha normal   (crashed on libmali)
 *  2. subpixel (rgb) glyphs     -> composite_glyphs, dual blend
 *  3. XRenderComposite with a component-alpha mask -> glamor_render.c dual blend
 * Exits 0 after XSync, so a dead server shows as an X error / exit 1. */
#include <stdio.h>
#include <X11/Xlib.h>
#include <X11/Xft/Xft.h>
#include <X11/extensions/Xrender.h>

int main(int argc, char **argv)
{
    int text = !(argc > 1 && argv[1][0] == 'c');
    Display *d = XOpenDisplay(NULL);
    if (!d) { fprintf(stderr, "no display\n"); return 1; }
    int s = DefaultScreen(d);
    Window w = XCreateSimpleWindow(d, RootWindow(d, s), 0, 0, 600, 200, 0, 0, WhitePixel(d, s));
    XMapWindow(d, w);
    XSync(d, False);
    Visual *v = DefaultVisual(d, s);
    Colormap cm = DefaultColormap(d, s);
    XftDraw *draw = XftDrawCreate(d, w, v, cm);
    XftColor black;
    XftColorAllocName(d, v, cm, "black", &black);

    XftFont *grey = XftFontOpen(d, s, XFT_FAMILY, XftTypeString, "monospace", XFT_PIXEL_SIZE, XftTypeDouble, 24.0,
                                XFT_ANTIALIAS, XftTypeBool, True, XFT_RGBA, XftTypeInteger, FC_RGBA_NONE, NULL);
    XftFont *rgb = XftFontOpen(d, s, XFT_FAMILY, XftTypeString, "monospace", XFT_PIXEL_SIZE, XftTypeDouble, 24.0,
                               XFT_ANTIALIAS, XftTypeBool, True, XFT_RGBA, XftTypeInteger, FC_RGBA_RGB, NULL);
    for (int i = 0; text && i < 20; i++) {
        XftDrawStringUtf8(draw, &black, grey, 10, 40, (const FcChar8 *)"grey antialiased glyphs", 23);
        XftDrawStringUtf8(draw, &black, rgb, 10, 80, (const FcChar8 *)"subpixel rgb glyphs", 19);
    }
    XSync(d, False);
    printf("glyphs drawn\n");

    /* component-alpha composite: solid source, ARGB mask with componentAlpha, onto the window */
    XRenderPictFormat *argb = XRenderFindStandardFormat(d, PictStandardARGB32);
    Pixmap mp = XCreatePixmap(d, w, 64, 64, 32);
    XRenderPictureAttributes pa = { .component_alpha = True };
    Picture mask = XRenderCreatePicture(d, mp, argb, CPComponentAlpha, &pa);
    XRenderColor mc = { 0x8000, 0x4000, 0xc000, 0xffff };
    XRenderFillRectangle(d, PictOpSrc, mask, &mc, 0, 0, 64, 64);
    XRenderColor red = { 0xffff, 0, 0, 0xffff };
    Picture src = XRenderCreateSolidFill(d, &red);
    Picture dst = XRenderCreatePicture(d, w, XRenderFindVisualFormat(d, v), 0, NULL);
    for (int i = 0; i < 20; i++)
        XRenderComposite(d, PictOpOver, src, mask, dst, 0, 0, 0, 0, 10 + i * 3, 110, 64, 64);
    XSync(d, False);
    printf("component-alpha composite drawn\n");
    {   /* diagnostics: mask content, and the same composite onto offscreen pixmaps */
        XImage *mi = XGetImage(d, mp, 5, 5, 1, 1, AllPlanes, ZPixmap);
        printf("mask pixel = %08lx (expect ff8040c0)\n", XGetPixel(mi, 0, 0));
        int depths[2] = { 24, 32 };
        for (int k = 0; k < 2; k++) {
            Pixmap op = XCreatePixmap(d, w, 64, 64, depths[k]);
            XRenderPictFormat *of = XRenderFindStandardFormat(d, depths[k] == 24 ? PictStandardRGB24 : PictStandardARGB32);
            Picture opic = XRenderCreatePicture(d, op, of, 0, NULL);
            XRenderColor white = { 0xffff, 0xffff, 0xffff, 0xffff };
            XRenderFillRectangle(d, PictOpSrc, opic, &white, 0, 0, 64, 64);
            XRenderComposite(d, PictOpOver, src, mask, opic, 0, 0, 0, 0, 0, 0, 64, 64);
            XImage *oi = XGetImage(d, op, 5, 5, 1, 1, AllPlanes, ZPixmap);
            printf("offscreen depth %d pixel = %08lx (expect ..ffbf40)\n", depths[k], XGetPixel(oi, 0, 0));
        }
    }
    XImage *im = XGetImage(d, w, 0, 0, 600, 200, AllPlanes, ZPixmap);
    unsigned long px = XGetPixel(im, 11, 140);
    printf("CA pixel (11,140) = %lu %lu %lu (expect ~255 191 64)\n", (px >> 16) & 255, (px >> 8) & 255, px & 255);
    px = XGetPixel(im, 70, 140);
    printf("CA pixel (70,140) = %lu %lu %lu (expect ~255 0 0)\n", (px >> 16) & 255, (px >> 8) & 255, px & 255);
    int grey_ink = 0, grey_col = 0, rgb_ink = 0, rgb_fringe = 0;
    for (int y = 15; y < 50; y++) for (int x = 10; x < 330; x++) {
        unsigned long q = XGetPixel(im, x, y);
        int r = (q >> 16) & 255, g = (q >> 8) & 255, b = q & 255;
        if ((q & 0xffffff) != 0xffffff) grey_ink++;
        if (r != g || g != b) grey_col++;
    }
    for (int y = 55; y < 90; y++) for (int x = 10; x < 300; x++) {
        unsigned long q = XGetPixel(im, x, y);
        int r = (q >> 16) & 255, g = (q >> 8) & 255, b = q & 255;
        if ((q & 0xffffff) != 0xffffff) rgb_ink++;
        if (r != g || g != b) rgb_fringe++;
    }
    printf("grey text: %d ink, %d coloured (expect 0); rgb text: %d ink, %d coloured (expect many)\n",
           grey_ink, grey_col, rgb_ink, rgb_fringe);
    XCloseDisplay(d);
    return 0;
}
