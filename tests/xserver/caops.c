#include <stdio.h>
#include <X11/Xlib.h>
#include <X11/extensions/Xrender.h>
/* component-alpha composites with several ops, sources and dest depths; prints one pixel each */
static Display *d; static Window w;
static Picture mk(int depth, Pixmap *pp) {
    *pp = XCreatePixmap(d, w, 64, 64, depth);
    return XRenderCreatePicture(d, *pp, XRenderFindStandardFormat(d, depth == 24 ? PictStandardRGB24 : PictStandardARGB32), 0, NULL);
}
int main(void) {
    d = XOpenDisplay(NULL); int s = DefaultScreen(d);
    w = XCreateSimpleWindow(d, RootWindow(d, s), 0, 0, 100, 100, 0, 0, 0); XMapWindow(d, w); XSync(d, False);
    XRenderColor bg = {0x4000,0x8000,0xffff,0xc000}, red = {0xc000,0x2000,0x0000,0xe000}, m = {0x8000,0x4000,0xc000,0xffff};
    Pixmap mp, sp; Picture mask = mk(32, &mp);
    XRenderFillRectangle(d, PictOpSrc, mask, &m, 0, 0, 64, 64);
    XRenderPictureAttributes pa = { .component_alpha = True }; XRenderChangePicture(d, mask, CPComponentAlpha, &pa);
    Picture spix = mk(32, &sp); XRenderFillRectangle(d, PictOpSrc, spix, &red, 0, 0, 64, 64);
    Picture srcs[2] = { XRenderCreateSolidFill(d, &red), spix }; const char *sn[2] = {"solid", "pixmap"};
    int ops[] = { PictOpOver, PictOpSrc, PictOpAdd, PictOpIn, PictOpOut, PictOpOverReverse, PictOpOutReverse, PictOpInReverse };
    const char *on[] = { "Over", "Src", "Add", "In", "Out", "OverReverse", "OutReverse", "InReverse" };
    int depths[2] = {32, 24};
    for (int k = 0; k < 2; k++) for (int si = 0; si < 2; si++) for (int o = 0; o < 8; o++) {
        Pixmap dp; Picture dst = mk(depths[k], &dp);
        XRenderFillRectangle(d, PictOpSrc, dst, &bg, 0, 0, 64, 64);
        XRenderComposite(d, ops[o], srcs[si], mask, dst, 0, 0, 0, 0, 0, 0, 64, 64);
        XSync(d, False);
        XImage *i = XGetImage(d, dp, 5, 5, 1, 1, AllPlanes, ZPixmap);
        unsigned long px = XGetPixel(i, 0, 0); if (depths[k] == 24) px &= 0xffffff;
        printf("d%d %-6s %-11s %08lx\n", depths[k], sn[si], on[o], px);
        XDestroyImage(i); XRenderFreePicture(d, dst); XFreePixmap(d, dp);
    }
    return 0;
}
