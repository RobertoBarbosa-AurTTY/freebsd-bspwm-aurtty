/*
 * MoveResize - Handle _NET_WM_MOVERESIZE requests for bspwm.
 *
 * bspwm ignores _NET_WM_MOVERESIZE, so client-side decorated windows
 * (e.g. Chrome's Picture-in-Picture) can't be dragged or resized by
 * clicking inside them. This daemon listens for those requests on the
 * root window and performs the move/resize on floating windows by
 * sending ConfigureRequests (which bspwm honors for floating nodes).
 *
 * Build: cc -O2 -o MoveResize MoveResize.c -lX11
 */
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <X11/cursorfont.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum {
    TOPLEFT, TOP, TOPRIGHT, RIGHT, BOTTOMRIGHT, BOTTOM, BOTTOMLEFT, LEFT,
    MOVE, SIZE_KEYBOARD, MOVE_KEYBOARD, CANCEL
};

#define EDGE 16 /* px from an edge that count as a resize handle */

static Display *dpy;
static Window root;
static Atom a_moveresize, a_supported;

static void advertise_support(void)
{
    Atom type;
    int format;
    unsigned long n, after;
    unsigned char *data = NULL;

    if (XGetWindowProperty(dpy, root, a_supported, 0, 4096, False, XA_ATOM,
                           &type, &format, &n, &after, &data) == Success && data) {
        Atom *atoms = (Atom *)data;
        for (unsigned long i = 0; i < n; i++)
            if (atoms[i] == a_moveresize) {
                XFree(data);
                return;
            }
        XFree(data);
    }
    XChangeProperty(dpy, root, a_supported, XA_ATOM, 32, PropModeAppend,
                    (unsigned char *)&a_moveresize, 1);
    XFlush(dpy);
}

static int get_geometry(Window w, int *x, int *y, int *wd, int *ht)
{
    Window r, child;
    unsigned int uw, uh, bw, depth;
    int gx, gy;

    if (!XGetGeometry(dpy, w, &r, &gx, &gy, &uw, &uh, &bw, &depth))
        return 0;
    if (!XTranslateCoordinates(dpy, w, root, 0, 0, x, y, &child))
        return 0;
    *wd = (int)uw;
    *ht = (int)uh;
    return 1;
}

static void handle(Window w, int dir)
{
    int wx, wy, ww, wh, px, py, dummy;
    unsigned int mask;
    Window rr, cr;
    XSizeHints hints;
    long supplied;
    int minw = 100, minh = 60, maxw = 1 << 15, maxh = 1 << 15;

    if (dir > MOVE)
        return;
    if (!get_geometry(w, &wx, &wy, &ww, &wh))
        return;

    if (XGetWMNormalHints(dpy, w, &hints, &supplied)) {
        if (hints.flags & PMinSize) { minw = hints.min_width; minh = hints.min_height; }
        if (hints.flags & PMaxSize) { maxw = hints.max_width; maxh = hints.max_height; }
    }

    XQueryPointer(dpy, root, &rr, &cr, &px, &py, &dummy, &dummy, &mask);
    unsigned int buttons = mask & (Button1Mask | Button2Mask | Button3Mask);
    if (!buttons)
        return; /* button already released */

    /* Client resize zones are often 1-2px thin: a "move" that starts
     * near an edge becomes a resize from that edge/corner instead. */
    if (dir == MOVE) {
        int l = px - wx < EDGE, r = wx + ww - px <= EDGE;
        int t = py - wy < EDGE, b = wy + wh - py <= EDGE;
        if (t && l) dir = TOPLEFT;
        else if (t && r) dir = TOPRIGHT;
        else if (b && l) dir = BOTTOMLEFT;
        else if (b && r) dir = BOTTOMRIGHT;
        else if (t) dir = TOP;
        else if (b) dir = BOTTOM;
        else if (l) dir = LEFT;
        else if (r) dir = RIGHT;
    }

    static const unsigned int shapes[] = {
        XC_top_left_corner, XC_top_side, XC_top_right_corner, XC_right_side,
        XC_bottom_right_corner, XC_bottom_side, XC_bottom_left_corner,
        XC_left_side, XC_fleur
    };
    Cursor cur = XCreateFontCursor(dpy, shapes[dir]);

    int grabbed = 0;
    for (int i = 0; i < 10 && !grabbed; i++) {
        grabbed = XGrabPointer(dpy, root, False,
                               ButtonReleaseMask | PointerMotionMask,
                               GrabModeAsync, GrabModeAsync, None, cur,
                               CurrentTime) == GrabSuccess;
        if (!grabbed)
            usleep(5000);
    }

    int lx = px, ly = py;
    for (;;) {
        int cx, cy;
        if (grabbed) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == ButtonRelease)
                break;
            if (ev.type != MotionNotify)
                continue;
            while (XCheckTypedEvent(dpy, MotionNotify, &ev))
                ; /* compress motion */
            cx = ev.xmotion.x_root;
            cy = ev.xmotion.y_root;
        } else {
            /* Someone else holds the pointer: poll it until release. */
            usleep(10000);
            XQueryPointer(dpy, root, &rr, &cr, &cx, &cy, &dummy, &dummy, &mask);
            if (!(mask & buttons))
                break;
            if (cx == lx && cy == ly)
                continue;
        }
        lx = cx; ly = cy;

        int dx = cx - px, dy = cy - py;
        int nx = wx, ny = wy, nw = ww, nh = wh;

        if (dir == MOVE) {
            nx += dx; ny += dy;
        } else {
            if (dir == TOPLEFT || dir == LEFT || dir == BOTTOMLEFT) { nw -= dx; }
            if (dir == TOPRIGHT || dir == RIGHT || dir == BOTTOMRIGHT) { nw += dx; }
            if (dir == TOPLEFT || dir == TOP || dir == TOPRIGHT) { nh -= dy; }
            if (dir == BOTTOMLEFT || dir == BOTTOM || dir == BOTTOMRIGHT) { nh += dy; }
            if (nw < minw) nw = minw;
            if (nw > maxw) nw = maxw;
            if (nh < minh) nh = minh;
            if (nh > maxh) nh = maxh;
            /* keep the opposite edge anchored */
            if (dir == TOPLEFT || dir == LEFT || dir == BOTTOMLEFT) nx = wx + ww - nw;
            if (dir == TOPLEFT || dir == TOP || dir == TOPRIGHT) ny = wy + wh - nh;
        }
        XMoveResizeWindow(dpy, w, nx, ny, (unsigned)nw, (unsigned)nh);
        XFlush(dpy);
    }

    if (grabbed)
        XUngrabPointer(dpy, CurrentTime);
    XFreeCursor(dpy, cur);
    XFlush(dpy);
}

static int ignore_errors(Display *d, XErrorEvent *e)
{
    (void)d; (void)e;
    return 0;
}

int main(void)
{
    if (!(dpy = XOpenDisplay(NULL))) {
        fprintf(stderr, "MoveResize: cannot open display\n");
        return 1;
    }
    XSetErrorHandler(ignore_errors);
    root = DefaultRootWindow(dpy);
    a_moveresize = XInternAtom(dpy, "_NET_WM_MOVERESIZE", False);
    a_supported = XInternAtom(dpy, "_NET_SUPPORTED", False);

    advertise_support();
    XSelectInput(dpy, root, SubstructureNotifyMask | PropertyChangeMask);

    XEvent ev;
    for (;;) {
        XNextEvent(dpy, &ev);
        if (ev.type == ClientMessage && ev.xclient.message_type == a_moveresize)
            handle(ev.xclient.window, (int)ev.xclient.data.l[2]);
        else if (ev.type == PropertyNotify && ev.xproperty.atom == a_supported)
            advertise_support(); /* bspwm rewrites it on restart */
    }
}
