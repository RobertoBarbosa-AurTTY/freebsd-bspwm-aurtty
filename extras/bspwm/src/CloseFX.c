/*
 * CloseFX - Particle effects when bspwm windows open and close.
 *
 * Close: keeps a fresh snapshot of visible windows (the focused one every
 * second, the others when they change). When bspwm reports node_remove, an
 * input-transparent ARGB overlay redraws the last snapshot and dissolves it
 * into particles that drift away.
 *
 * Open: new top-level windows get _NET_WM_WINDOW_OPACITY = 0 as soon as they
 * are created, so the compositor keeps them invisible. Once bspwm manages one
 * and it has drawn its content, the snapshot is assembled from particles
 * flying in, then the real window is revealed. Windows that bspwm does not
 * manage (bars, docks) are revealed after a short timeout, and every hidden
 * window is restored when CloseFX exits.
 *
 * Open styles (CloseFX --open <style>):
 *   particles  particles fly in from the left and assemble the window (default)
 *   teleport   a beam of light scans down, materializing the window behind it
 *   random     one of the above, picked for each window
 *
 * Needs a compositor (picom).
 *
 * Build: cc -O2 -o CloseFX CloseFX.c -lX11 -lXext -lXfixes -lm
 */
#define _GNU_SOURCE
#include <strings.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/Xatom.h>
#include <X11/extensions/XShm.h>
#include <X11/extensions/Xfixes.h>
#include <X11/extensions/shape.h>
#include <sys/ipc.h>
#include <sys/shm.h>
#include <sys/select.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <math.h>
#include <unistd.h>

#define MAX_CACHE     96
#define MAX_ANIMS     8
#define MAX_PENDING   64
#define MAX_PARTICLES 10000
#define FPS           60.0
#define FOCUS_REFRESH 1.0   /* s between snapshots of the focused window */
#define ALL_REFRESH   5.0   /* s between snapshots of other windows */
#define SWEEP         0.30  /* s for the dissolve to cross the window */
#define MARGIN_L 80
#define MARGIN_R 320
#define MARGIN_T 300
#define MARGIN_B 60

#define OPEN_DELAY    0.12  /* s after node_add before the first snapshot */
#define OPEN_RETRY    0.08  /* s between snapshots while the window is blank */
#define OPEN_TRIES    5
#define SWEEP_IN      0.28  /* s for the assembly to cross the window */
#define OPEN_HOLD     0.22  /* s of cross-fade between overlay and real window */
#define MAP_TIMEOUT   0.5   /* s a hidden window may wait for node_add */
#define MARGIN_O      240

#define TELE_SCAN     0.40  /* s for the beam to cross the window */
#define TELE_GLOW     0.09  /* s a row keeps glowing after the beam */
#define TELE_FADE     0.04  /* s for a row to fade in behind the beam */
#define TELE_JITTER   0.05  /* s a row keeps jittering after the beam */
#define TELE_COLOR    0x7fdbffu /* beam / glow color (RGB) */

enum { OPEN_PARTICLES, OPEN_TELEPORT, OPEN_RANDOM };

typedef struct {
    Window id;
    unsigned long desk;
    int x, y, w, h;
    uint32_t *pix;      /* premultiplied ARGB, w*h */
    double due;         /* scheduled snapshot time, 0 = none */
    double last;        /* last snapshot time */
    int hidden;
    int opening;        /* waiting for content to play the open effect */
    int tries;
    double open_due;
} Cache;

typedef struct {
    float x0, y0, vx, vy, delay, life, phase;
    uint32_t col;
    int cx, cy;         /* cell origin inside the window */
} Particle;

typedef struct {
    int active;
    int open;           /* 1 = assemble (open), 0 = dissolve (close) */
    int style;          /* open style */
    Window win;
    Window client;      /* open: the window being revealed */
    int revealed;
    GC gc;
    XImage *img;
    XShmSegmentInfo shm;
    int use_shm;
    uint32_t *buf;
    int ox, oy, W, H;   /* overlay geometry (screen) */
    int wx, wy, ww, wh; /* window geometry relative to overlay */
    uint32_t *src;
    int step;
    Particle *p;
    int n;
    double t0, end, done;
} Anim;

typedef struct {
    Window id;
    double deadline;
} Pending;

static Display *dpy;
static Window root;
static int scr, sw, sh, have_shm;
static XVisualInfo vinfo;
static Colormap cmap;
static Atom a_type, a_type_notif, a_opacity, a_mark, a_bypass, a_state, a_fullscreen;
static Cache cache[MAX_CACHE];
static Anim anims[MAX_ANIMS];
static Pending pending[MAX_PENDING];
static Window focused;
static double last_all;
static int debug;
static int open_style = OPEN_PARTICLES;
static volatile sig_atomic_t quit;
#define DBG(...) do { if (debug) { fprintf(stderr, __VA_ARGS__); fflush(stderr); } } while (0)

static double now(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec + ts.tv_nsec / 1e9;
}

static float frand(void) { return (float)rand() / (float)RAND_MAX; }

static int ignore_errors(Display *d, XErrorEvent *e) { (void)d; (void)e; return 0; }

static void on_signal(int s) { (void)s; quit = 1; }

/* ---------------- hiding new windows ---------------- */

static int is_hidden_by_us(Window w)
{
    Atom type;
    int fmt;
    unsigned long n, after;
    unsigned char *data = NULL;
    if (XGetWindowProperty(dpy, w, a_mark, 0, 1, False, AnyPropertyType,
                           &type, &fmt, &n, &after, &data) != Success)
        return 0;
    if (data)
        XFree(data);
    return type != None;
}

static void hide_window(Window w)
{
    unsigned long zero = 0, one = 1;
    XChangeProperty(dpy, w, a_mark, XA_CARDINAL, 32, PropModeReplace, (unsigned char *)&one, 1);
    XChangeProperty(dpy, w, a_opacity, XA_CARDINAL, 32, PropModeReplace, (unsigned char *)&zero, 1);
}

static void reveal_window(Window w)
{
    if (!is_hidden_by_us(w))
        return;
    XDeleteProperty(dpy, w, a_opacity);
    XDeleteProperty(dpy, w, a_mark);
    XFlush(dpy);
    DBG("reveal 0x%lx\n", w);
}

static void reveal_all(void)
{
    Window r, p, *kids = NULL;
    unsigned int n = 0;
    if (XQueryTree(dpy, root, &r, &p, &kids, &n)) {
        for (unsigned int i = 0; i < n; i++)
            reveal_window(kids[i]);
        if (kids)
            XFree(kids);
    }
    XSync(dpy, False);
}

static void pending_add(Window w, double deadline)
{
    for (int i = 0; i < MAX_PENDING; i++)
        if (pending[i].id == w) { pending[i].deadline = deadline; return; }
    for (int i = 0; i < MAX_PENDING; i++)
        if (!pending[i].id) { pending[i].id = w; pending[i].deadline = deadline; return; }
    reveal_window(w); /* no room: don't risk leaving it invisible */
}

static void pending_del(Window w)
{
    for (int i = 0; i < MAX_PENDING; i++)
        if (pending[i].id == w)
            pending[i].id = 0;
}

/* ---------------- cache ---------------- */

static Cache *find(Window id)
{
    for (int i = 0; i < MAX_CACHE; i++)
        if (cache[i].id == id)
            return &cache[i];
    return NULL;
}

static Cache *add(Window id, unsigned long desk)
{
    Cache *c = find(id);
    if (c) {
        if (desk) c->desk = desk;
        return c;
    }
    for (int i = 0; i < MAX_CACHE; i++)
        if (!cache[i].id) {
            memset(&cache[i], 0, sizeof(Cache));
            cache[i].id = id;
            cache[i].desk = desk;
            return &cache[i];
        }
    return NULL;
}

static void drop(Cache *c)
{
    free(c->pix);
    memset(c, 0, sizeof(Cache));
}

static void snapshot(Cache *c)
{
    XWindowAttributes a;
    Window child;
    int x, y;

    c->due = 0;
    if (c->hidden || !XGetWindowAttributes(dpy, c->id, &a) || a.map_state != IsViewable)
        return;
    if (a.width < 16 || a.height < 16)
        return;
    if (!XTranslateCoordinates(dpy, c->id, root, 0, 0, &x, &y, &child))
        return;

    XImage *im = XGetImage(dpy, c->id, 0, 0, a.width, a.height, AllPlanes, ZPixmap);
    if (!im)
        return;
    if (im->bits_per_pixel != 32) {
        XDestroyImage(im);
        return;
    }

    uint32_t *pix = realloc(c->pix, (size_t)a.width * a.height * 4);
    if (!pix) {
        XDestroyImage(im);
        return;
    }
    int opaque = a.depth != 32;
    for (int row = 0; row < a.height; row++) {
        uint32_t *s = (uint32_t *)(im->data + (size_t)row * im->bytes_per_line);
        uint32_t *d = pix + (size_t)row * a.width;
        if (opaque)
            for (int col = 0; col < a.width; col++)
                d[col] = s[col] | 0xff000000u;
        else
            memcpy(d, s, (size_t)a.width * 4);
    }
    XDestroyImage(im);

    c->pix = pix;
    c->x = x; c->y = y; c->w = a.width; c->h = a.height;
    c->last = now();
    DBG("snap 0x%lx %dx%d+%d+%d\n", c->id, c->w, c->h, c->x, c->y);
}

/* a window that has not drawn yet is a single flat color */
static int is_blank(const Cache *c)
{
    size_t n = (size_t)c->w * c->h;
    uint32_t first = c->pix[0];
    for (size_t i = 0; i < n; i += 61)
        if (c->pix[i] != first)
            return 0;
    return 1;
}

/* ---------------- animation ---------------- */

static inline void blend(uint32_t *d, uint32_t s, unsigned a)
{
    /* s is premultiplied ARGB, a is extra opacity 0..256 */
    unsigned sa = ((s >> 24) * a) >> 8;
    unsigned ia = 255 - sa;
    unsigned sr = (((s >> 16) & 255) * a) >> 8;
    unsigned sg = (((s >> 8) & 255) * a) >> 8;
    unsigned sb = ((s & 255) * a) >> 8;
    uint32_t v = *d;
    unsigned r = sr + ((((v >> 16) & 255) * ia) >> 8);
    unsigned g = sg + ((((v >> 8) & 255) * ia) >> 8);
    unsigned b = sb + (((v & 255) * ia) >> 8);
    unsigned al = sa + (((v >> 24) * ia) >> 8);
    *d = (al > 255 ? 255u : al) << 24 | (r > 255 ? 255u : r) << 16 |
         (g > 255 ? 255u : g) << 8 | (b > 255 ? 255u : b);
}

static inline uint32_t scale_px(uint32_t s, unsigned a)
{
    return (((s >> 24) * a) >> 8) << 24 | ((((s >> 16) & 255) * a) >> 8) << 16 |
           ((((s >> 8) & 255) * a) >> 8) << 8 | (((s & 255) * a) >> 8);
}

static void anim_free(Anim *an)
{
    if (an->open && !an->revealed)
        reveal_window(an->client);
    if (an->gc)
        XFreeGC(dpy, an->gc);
    if (an->win)
        XDestroyWindow(dpy, an->win);
    if (an->img) {
        if (an->use_shm) {
            XShmDetach(dpy, &an->shm);
            XSync(dpy, False);
            an->img->data = NULL;
            XDestroyImage(an->img);
            shmdt(an->shm.shmaddr);
        } else {
            XDestroyImage(an->img); /* frees buf */
        }
    }
    free(an->src);
    free(an->p);
    memset(an, 0, sizeof(Anim));
    XFlush(dpy);
}

/* open = 0: dissolve the snapshot (takes ownership of c->pix)
 * open = 1: assemble the snapshot (copies c->pix) and reveal the window */
static int start_anim(Cache *c, int open)
{
    Anim *an = NULL;
    for (int i = 0; i < MAX_ANIMS; i++)
        if (!anims[i].active) { an = &anims[i]; break; }
    if (!an || !c->pix)
        return 0;

    int ml = open ? MARGIN_O : MARGIN_L, mr = open ? MARGIN_O : MARGIN_R;
    int mt = open ? MARGIN_O : MARGIN_T, mb = open ? MARGIN_O : MARGIN_B;
    int ox = c->x - ml, oy = c->y - mt;
    int ex = c->x + c->w + mr, ey = c->y + c->h + mb;
    if (ox < 0) ox = 0;
    if (oy < 0) oy = 0;
    if (ex > sw) ex = sw;
    if (ey > sh) ey = sh;
    int W = ex - ox, H = ey - oy;
    if (W <= 0 || H <= 0)
        return 0;

    memset(an, 0, sizeof(Anim));
    an->open = open;
    an->client = c->id;
    an->ox = ox; an->oy = oy; an->W = W; an->H = H;
    an->wx = c->x - ox; an->wy = c->y - oy; an->ww = c->w; an->wh = c->h;
    if (open) {
        size_t sz = (size_t)c->w * c->h * 4;
        if (!(an->src = malloc(sz)))
            return 0;
        memcpy(an->src, c->pix, sz);
    } else {
        an->src = c->pix;  /* take ownership */
        c->pix = NULL;
    }

    /* image buffer */
    if (have_shm) {
        an->img = XShmCreateImage(dpy, vinfo.visual, 32, ZPixmap, NULL, &an->shm, W, H);
        if (an->img) {
            an->shm.shmid = shmget(IPC_PRIVATE, (size_t)an->img->bytes_per_line * H, IPC_CREAT | 0600);
            if (an->shm.shmid >= 0) {
                an->shm.shmaddr = an->img->data = shmat(an->shm.shmid, NULL, 0);
                an->shm.readOnly = False;
                XShmAttach(dpy, &an->shm);
                XSync(dpy, False);
                shmctl(an->shm.shmid, IPC_RMID, NULL);
                an->use_shm = 1;
            } else {
                XDestroyImage(an->img);
                an->img = NULL;
            }
        }
    }
    if (!an->img) {
        char *data = malloc((size_t)W * H * 4);
        an->img = XCreateImage(dpy, vinfo.visual, 32, ZPixmap, 0, data, W, H, 32, 0);
    }
    an->buf = (uint32_t *)an->img->data;

    an->style = !open ? OPEN_PARTICLES :
                open_style == OPEN_RANDOM ? (rand() & 1 ? OPEN_TELEPORT : OPEN_PARTICLES) :
                open_style;
    float maxend = 0;
    if (an->style == OPEN_TELEPORT) {
        an->step = 1;
        maxend = TELE_SCAN * (1 + 40.0f / (c->h + 40)) + TELE_GLOW * 2;
        goto window;
    }

    /* particles: one per cell */
    int step = (int)ceil(sqrt((double)c->w * c->h / MAX_PARTICLES));
    if (step < 4) step = 4;
    int gw = (c->w + step - 1) / step, gh = (c->h + step - 1) / step;
    an->step = step;
    an->p = malloc(sizeof(Particle) * gw * gh);
    an->n = 0;
    float mx = c->w / 2.0f, my = c->h / 2.0f;
    for (int gy = 0; gy < gh; gy++)
        for (int gx = 0; gx < gw; gx++) {
            int cx = gx * step, cy = gy * step;
            int px = cx + step / 2, py = cy + step / 2;
            if (px >= c->w) px = c->w - 1;
            if (py >= c->h) py = c->h - 1;
            uint32_t col = an->src[(size_t)py * c->w + px];
            Particle *p = &an->p[an->n++];
            float fx = (float)cx / c->w, fy = (float)cy / c->h;
            float dx = cx - mx, dy = cy - my, dl = sqrtf(dx * dx + dy * dy) + 1;
            p->cx = cx; p->cy = cy;
            p->col = col;
            p->x0 = an->wx + cx + step / 2.0f;
            p->y0 = an->wy + cy + step / 2.0f;
            p->phase = frand() * 6.2832f;
            if (open) {
                /* assembly sweeps from the bottom-left corner to the top-right;
                 * (vx, vy) is the start offset, particles fly in from the left */
                p->delay = SWEEP_IN * (fx * 0.65f + (1 - fy) * 0.35f) + frand() * 0.10f;
                p->life = 0.28f + frand() * 0.22f;
                p->vx = -(60 + frand() * 200) + dx / dl * 60;
                p->vy = (frand() - 0.5f) * 160 + dy / dl * 50;
            } else {
                /* dissolve sweeps from the top-right corner to the bottom-left */
                p->delay = SWEEP * ((1 - fx) * 0.65f + fy * 0.35f) + frand() * 0.12f;
                p->life = 0.45f + frand() * 0.45f;
                p->vx = 70 + frand() * 230 + dx / dl * 50;
                p->vy = -(30 + frand() * 150) + dy / dl * 30;
            }
            if (p->delay + p->life > maxend)
                maxend = p->delay + p->life;
        }

window:;
    XSetWindowAttributes wa = {0};
    wa.override_redirect = True;
    wa.background_pixel = 0;
    wa.border_pixel = 0;
    wa.colormap = cmap;
    an->win = XCreateWindow(dpy, root, ox, oy, W, H, 0, 32, InputOutput, vinfo.visual,
                            CWOverrideRedirect | CWBackPixel | CWBorderPixel | CWColormap, &wa);
    XClassHint ch = { "CloseFX", "CloseFX" };
    XSetClassHint(dpy, an->win, &ch);
    XStoreName(dpy, an->win, "CloseFX");
    XChangeProperty(dpy, an->win, a_type, XA_ATOM, 32, PropModeReplace,
                    (unsigned char *)&a_type_notif, 1);
    XserverRegion empty = XFixesCreateRegion(dpy, NULL, 0);
    XFixesSetWindowShapeRegion(dpy, an->win, ShapeInput, 0, 0, empty);
    XFixesDestroyRegion(dpy, empty);
    an->gc = XCreateGC(dpy, an->win, 0, NULL); /* depth-32 GC; DefaultGC is depth 24 */
    XMapRaised(dpy, an->win);

    an->t0 = now();
    an->end = an->t0 + maxend + 0.05;
    an->done = open ? an->end + OPEN_HOLD : an->end;
    an->active = 1;
    DBG("anim %s%s %dx%d+%d+%d particles=%d step=%d shm=%d\n", open ? "open" : "close", an->style == OPEN_TELEPORT ? "/teleport" : "",
        W, H, ox, oy, an->n, an->step, an->use_shm);
    return 1;
}

/* copy one cell of the snapshot into the overlay */
static void draw_cell(Anim *an, Particle *p, int stride)
{
    int x0 = an->wx + p->cx, y0 = an->wy + p->cy;
    for (int yy = 0; yy < an->step; yy++) {
        int sy = p->cy + yy, dy = y0 + yy;
        if (sy >= an->wh || dy < 0 || dy >= an->H) continue;
        for (int xx = 0; xx < an->step; xx++) {
            int sx = p->cx + xx, dx = x0 + xx;
            if (sx >= an->ww || dx < 0 || dx >= an->W) continue;
            an->buf[(size_t)dy * stride + dx] = an->src[(size_t)sy * an->ww + sx];
        }
    }
}

static void draw_particle(Anim *an, Particle *p, float x, float y, float size, unsigned a, int stride)
{
    int s = (int)(size + 0.5f);
    if (s < 1) s = 1;
    int ix = (int)(x - s / 2.0f), iy = (int)(y - s / 2.0f);
    for (int yy = 0; yy < s; yy++) {
        int dy = iy + yy;
        if (dy < 0 || dy >= an->H) continue;
        for (int xx = 0; xx < s; xx++) {
            int dx = ix + xx;
            if (dx < 0 || dx >= an->W) continue;
            blend(&an->buf[(size_t)dy * stride + dx], p->col, a);
        }
    }
}

static inline uint32_t add_glow(uint32_t px, unsigned g)
{
    /* add premultiplied glow of strength g (0..256) to px */
    unsigned ga = (200 * g) >> 8;
    unsigned r = ((px >> 16) & 255) + ((((TELE_COLOR >> 16) & 255) * g) >> 8);
    unsigned gg = ((px >> 8) & 255) + ((((TELE_COLOR >> 8) & 255) * g) >> 8);
    unsigned b = (px & 255) + (((TELE_COLOR & 255) * g) >> 8);
    unsigned a = (px >> 24) + ga;
    if (r > 255) r = 255;
    if (gg > 255) gg = 255;
    if (b > 255) b = 255;
    if (a > 255) a = 255;
    if (a < r) a = r;
    if (a < gg) a = gg;
    if (a < b) a = b;
    return a << 24 | r << 16 | gg << 8 | b;
}

static void draw_teleport(Anim *an, double t, int stride)
{
    float v = (an->wh + 40) / (float)TELE_SCAN;   /* beam speed, px/s */
    float beam = -20 + v * (float)t;               /* beam row inside the window */
    unsigned frame = (unsigned)(t * FPS);

    for (int y = 0; y < an->wh; y++) {
        float d = (beam - y) / v;                  /* s since the beam passed */
        if (d < 0)
            break;
        int dy = an->wy + y;
        if (dy < 0 || dy >= an->H) continue;
        float fa = d / TELE_FADE;
        unsigned a = fa >= 1 ? 256 : (unsigned)(fa * 256);
        unsigned g = (unsigned)(256 * expf(-d / TELE_GLOW * 2.3f));
        int shift = 0;
        if (d < TELE_JITTER) {
            unsigned h = (unsigned)y * 2654435761u ^ frame * 40503u;
            shift = (int)((h >> 16) % 15) - 7;
            shift = (int)(shift * (1 - d / TELE_JITTER));
        }
        uint32_t *row = an->buf + (size_t)dy * stride;
        const uint32_t *src = an->src + (size_t)y * an->ww;
        for (int x = 0; x < an->ww; x++) {
            int sx = x - shift;
            if (sx < 0 || sx >= an->ww) continue;
            int dx = an->wx + x;
            if (dx < 0 || dx >= an->W) continue;
            uint32_t px = a == 256 ? src[sx] : scale_px(src[sx], a);
            row[dx] = g > 2 ? add_glow(px, g) : px;
        }
    }

    /* the beam: bright core with a soft halo, a bit wider than the window */
    if (beam < -12 || beam > an->wh + 12)
        return;
    int ext = 24;
    for (int o = -12; o <= 12; o++) {
        int dy = an->wy + (int)beam + o;
        if (dy < 0 || dy >= an->H) continue;
        float k = o >= -1 && o <= 1 ? 1.0f : expf(-fabsf((float)o) / 4.0f) * 0.7f;
        unsigned g = (unsigned)(k * 256);
        for (int x = -ext; x < an->ww + ext; x++) {
            int dx = an->wx + x;
            if (dx < 0 || dx >= an->W) continue;
            /* taper the ends of the beam */
            float e = x < 0 ? 1 + x / (float)ext : x >= an->ww ? 1 - (x - an->ww) / (float)ext : 1;
            unsigned ge = (unsigned)(g * e);
            uint32_t *d = &an->buf[(size_t)dy * stride + dx];
            *d = add_glow(*d, ge);
            if (o >= -1 && o <= 1)  /* white-hot core */
                blend(d, 0xffffffffu, (unsigned)(180 * e));
        }
    }
}

static void draw(Anim *an, double t)
{
    int H = an->H, step = an->step;
    memset(an->buf, 0, (size_t)an->img->bytes_per_line * H);
    int stride = an->img->bytes_per_line / 4;

    if (an->open && t >= an->end - an->t0) {
        /* hold: the full snapshot fades out while the real window fades in */
        float k = 1 - (float)((t - (an->end - an->t0)) / OPEN_HOLD);
        unsigned a = k <= 0 ? 0 : (unsigned)(k * 256);
        for (int y = 0; y < an->wh; y++) {
            int dy = an->wy + y;
            if (dy < 0 || dy >= H) continue;
            for (int x = 0; x < an->ww; x++) {
                int dx = an->wx + x;
                if (dx < 0 || dx >= an->W) continue;
                an->buf[(size_t)dy * stride + dx] = scale_px(an->src[(size_t)y * an->ww + x], a);
            }
        }
    } else if (an->style == OPEN_TELEPORT) {
        draw_teleport(an, t, stride);
    } else {
        for (int i = 0; i < an->n; i++) {
            Particle *p = &an->p[i];
            float pt = (float)t - p->delay;
            if (an->open) {
                if (pt >= p->life) {          /* landed: real pixels */
                    draw_cell(an, p, stride);
                    continue;
                }
                if (pt < 0 || !(p->col >> 24))
                    continue;
                float u = pt / p->life, k = 1 - u, e = k * k * k;
                float x = p->x0 + p->vx * e + 10 * k * sinf(p->phase + pt * 7);
                float y = p->y0 + p->vy * e;
                float fade = u * 2.5f > 1 ? 1 : u * 2.5f;
                draw_particle(an, p, x, y, step * (0.45f + 0.55f * u), (unsigned)(fade * 256), stride);
            } else {
                if (pt < 0) {                 /* not released yet: real pixels */
                    draw_cell(an, p, stride);
                    continue;
                }
                if (pt >= p->life || !(p->col >> 24))
                    continue;
                float u = pt / p->life;
                float x = p->x0 + p->vx * pt + 10 * sinf(p->phase + pt * 7);
                float y = p->y0 + p->vy * pt - 40 * pt * pt;
                float fade = (1 - u) * (1 - u);
                draw_particle(an, p, x, y, step * (1 - 0.55f * u), (unsigned)(fade * 256), stride);
            }
        }
    }

    if (an->use_shm)
        XShmPutImage(dpy, an->win, an->gc, an->img, 0, 0, 0, 0, an->W, H, False);
    else
        XPutImage(dpy, an->win, an->gc, an->img, 0, 0, 0, 0, an->W, H);
}

/* ---------------- bspwm events ---------------- */

static int query_ok(const char *cmd)
{
    FILE *f = popen(cmd, "r");
    char line[64];
    int found = 0;
    if (!f)
        return 1;
    while (fgets(line, sizeof line, f))
        found = 1;
    pclose(f);
    return found;
}

static int desktop_active(unsigned long desk)
{
    char cmd[96];
    snprintf(cmd, sizeof cmd, "bspc query -D -d 0x%08lX.active 2>/dev/null", desk);
    return query_ok(cmd);
}

static int is_game_window(Window w)
{
    /* Games (gamescope, Wine, fullscreen Vulkan/GL) must never be hidden:
     * they present outside the compositor's normal path, so an opacity-0
     * window can stay invisible while it grabs the pointer. */
    Atom type;
    int fmt, game = 0;
    unsigned long n, after;
    unsigned char *data = NULL;
    XClassHint ch = {0};
    if (XGetClassHint(dpy, w, &ch)) {
        const char *k = ch.res_class ? ch.res_class : "";
        const char *i = ch.res_name ? ch.res_name : "";
        game = !strcasecmp(k, "gamescope") || strstr(k, "steam_app") ||
               strcasestr(k, ".exe") || strcasestr(i, ".exe");
        if (ch.res_name) XFree(ch.res_name);
        if (ch.res_class) XFree(ch.res_class);
    }
    if (!game && XGetWindowProperty(dpy, w, a_bypass, 0, 1, False, XA_CARDINAL,
                                    &type, &fmt, &n, &after, &data) == Success && data) {
        game = n && ((unsigned long *)data)[0] == 1;
        XFree(data);
        data = NULL;
    }
    if (!game && XGetWindowProperty(dpy, w, a_state, 0, 32, False, XA_ATOM,
                                    &type, &fmt, &n, &after, &data) == Success && data) {
        for (unsigned long j = 0; j < n; j++)
            if (((Atom *)data)[j] == a_fullscreen)
                game = 1;
        XFree(data);
    }
    return game;
}

static int wants_open_fx(Window w, unsigned long desk)
{
    char cmd[96];
    XClassHint ch = {0};
    int skip = 0;
    if (is_game_window(w))
        return 0;
    if (XGetClassHint(dpy, w, &ch)) {
        /* the scratchpad has its own picom animation */
        skip = (ch.res_class && strstr(ch.res_class, "scratch")) ||
               (ch.res_name && strstr(ch.res_name, "scratch"));
        if (ch.res_name) XFree(ch.res_name);
        if (ch.res_class) XFree(ch.res_class);
    }
    if (skip || !desktop_active(desk))
        return 0;
    snprintf(cmd, sizeof cmd, "bspc query -N -n 0x%08lX.!hidden 2>/dev/null", w);
    return query_ok(cmd);
}

static void on_event(char *line)
{
    char ev[32], a1[32], a2[32], a3[32], a4[32], a5[32];
    int n = sscanf(line, "%31s %31s %31s %31s %31s %31s", ev, a1, a2, a3, a4, a5);
    if (n < 4)
        return;
    double t = now();
    unsigned long desk = strtoul(a2, NULL, 0);

    if (!strcmp(ev, "node_add") && n >= 5) {
        Window w = strtoul(a4, NULL, 0);
        Cache *c = add(w, desk);
        if (c) c->due = t + 0.5;
        if (is_hidden_by_us(w)) {
            pending_del(w);
            if (c && wants_open_fx(w, desk)) {
                c->opening = 1;
                c->tries = 0;
                c->open_due = t + OPEN_DELAY;
            } else {
                reveal_window(w);
            }
        }
    } else if (!strcmp(ev, "node_remove")) {
        Window w = strtoul(a3, NULL, 0);
        pending_del(w);
        for (int i = 0; i < MAX_ANIMS; i++)
            if (anims[i].active && anims[i].open && anims[i].client == w)
                anim_free(&anims[i]);
        Cache *c = find(w);
        DBG("remove %s cached=%d pix=%d hidden=%d\n", a3, c != NULL, c && c->pix, c && c->hidden);
        if (!c)
            return;
        if (c->pix && !c->hidden && !c->opening && desktop_active(c->desk ? c->desk : desk))
            start_anim(c, 0);
        drop(c);
    } else if (!strcmp(ev, "node_focus")) {
        focused = strtoul(a3, NULL, 0);
        Cache *c = add(focused, desk);
        if (c) c->due = t + 0.05;
    } else if (!strcmp(ev, "node_geometry") || !strcmp(ev, "node_state")) {
        Cache *c = add(strtoul(a3, NULL, 0), desk);
        if (c) c->due = t + 0.35;
    } else if (!strcmp(ev, "node_flag") && n >= 6) {
        Cache *c = add(strtoul(a3, NULL, 0), desk);
        if (c && !strcmp(a4, "hidden")) {
            c->hidden = !strcmp(a5, "on");
            if (!c->hidden) c->due = t + 0.35;
        }
    } else if (!strcmp(ev, "node_transfer") && n >= 6) {
        /* node_transfer <src_m> <src_d> <src_n> <dst_m> <dst_d> <dst_n> */
        char a6[32] = "", a7[32] = "";
        sscanf(line, "%*s %*s %*s %31s %*s %31s %31s", a3, a6, a7);
        Cache *c = find(strtoul(a3, NULL, 0));
        if (c) { c->desk = strtoul(a6, NULL, 0); c->due = t + 0.35; }
    } else if (!strcmp(ev, "desktop_focus")) {
        for (int i = 0; i < MAX_CACHE; i++)
            if (cache[i].id && cache[i].desk == strtoul(a2, NULL, 0))
                cache[i].due = t + 0.4;
    }
}

static void on_xevent(XEvent *e)
{
    if (e->type == CreateNotify) {
        XCreateWindowEvent *ce = &e->xcreatewindow;
        if (ce->parent == root && !ce->override_redirect)
            hide_window(ce->window);
    } else if (e->type == MapNotify) {
        XMapEvent *me = &e->xmap;
        if (!is_hidden_by_us(me->window))
            return;
        /* Became override-redirect after creation (rofi, menus): bspwm will
         * never manage it, so reveal now or it stays invisible while it
         * holds the keyboard grab. */
        if (me->override_redirect || is_game_window(me->window)) {
            pending_del(me->window);
            reveal_window(me->window);
            return;
        }
        Cache *c = find(me->window);
        if (c && c->opening)
            return;
        for (int i = 0; i < MAX_ANIMS; i++)
            if (anims[i].active && anims[i].open && anims[i].client == me->window)
                return;
        /* bspwm should report node_add soon; if not (docks, unmanaged), reveal */
        pending_add(me->window, now() + MAP_TIMEOUT);
    }
}

static void seed(void)
{
    FILE *f = popen("for d in $(bspc query -D); do for n in $(bspc query -N -d $d -n .window); do echo $n $d; done; done", "r");
    char line[128];
    double t = now();
    int i = 0;
    if (!f)
        return;
    while (fgets(line, sizeof line, f)) {
        char *end;
        Window id = strtoul(line, &end, 0);
        unsigned long desk = strtoul(end, NULL, 0);
        Cache *c = add(id, desk);
        if (c) c->due = t + 0.2 + 0.1 * i++;
    }
    pclose(f);
    f = popen("bspc query -N -n focused.window", "r");
    if (f && fgets(line, sizeof line, f))
        focused = strtoul(line, NULL, 0);
    if (f) pclose(f);
}

static void cleanup(void)
{
    for (int i = 0; i < MAX_ANIMS; i++)
        if (anims[i].active)
            anim_free(&anims[i]);
    reveal_all();
}

int main(int argc, char **argv)
{
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--open") && i + 1 < argc) {
            const char *st = argv[++i];
            if (!strcmp(st, "teleport")) open_style = OPEN_TELEPORT;
            else if (!strcmp(st, "particles")) open_style = OPEN_PARTICLES;
            else if (!strcmp(st, "random")) open_style = OPEN_RANDOM;
            else { fprintf(stderr, "CloseFX: unknown open style '%s'\n", st); return 1; }
        } else {
            fprintf(stderr, "usage: CloseFX [--open particles|teleport|random]\n");
            return 1;
        }
    }

    if (!(dpy = XOpenDisplay(NULL))) {
        fprintf(stderr, "CloseFX: cannot open display\n");
        return 1;
    }
    XSetErrorHandler(ignore_errors);
    debug = getenv("CLOSEFX_DEBUG") != NULL;
    scr = DefaultScreen(dpy);
    root = RootWindow(dpy, scr);
    sw = DisplayWidth(dpy, scr);
    sh = DisplayHeight(dpy, scr);
    if (!XMatchVisualInfo(dpy, scr, 32, TrueColor, &vinfo)) {
        fprintf(stderr, "CloseFX: no 32-bit visual\n");
        return 1;
    }
    cmap = XCreateColormap(dpy, root, vinfo.visual, AllocNone);
    have_shm = XShmQueryExtension(dpy);
    a_type = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE", False);
    a_type_notif = XInternAtom(dpy, "_NET_WM_WINDOW_TYPE_NOTIFICATION", False);
    a_opacity = XInternAtom(dpy, "_NET_WM_WINDOW_OPACITY", False);
    a_mark = XInternAtom(dpy, "_CLOSEFX_HIDDEN", False);
    a_bypass = XInternAtom(dpy, "_NET_WM_BYPASS_COMPOSITOR", False);
    a_state = XInternAtom(dpy, "_NET_WM_STATE", False);
    a_fullscreen = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
    srand((unsigned)time(NULL));

    struct sigaction sa = {0};
    sa.sa_handler = on_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGHUP, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);

    /* windows left hidden by a previous instance */
    reveal_all();
    XSelectInput(dpy, root, SubstructureNotifyMask);

    FILE *bs = popen("exec bspc subscribe node_add node_remove node_focus node_geometry "
                     "node_state node_flag node_transfer desktop_focus", "r");
    if (!bs) {
        fprintf(stderr, "CloseFX: cannot run bspc subscribe\n");
        return 1;
    }
    int bfd = fileno(bs), xfd = ConnectionNumber(dpy);
    char lbuf[4096];
    size_t llen = 0;

    seed();
    double next_frame = 0;

    while (!quit) {
        double t = now();
        int animating = 0;
        for (int i = 0; i < MAX_ANIMS; i++)
            animating |= anims[i].active;

        double timeout = animating ? next_frame - t : 0.05;
        if (timeout < 0) timeout = 0;
        struct timeval tv = { (time_t)timeout, (suseconds_t)((timeout - (time_t)timeout) * 1e6) };
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(bfd, &fds);
        FD_SET(xfd, &fds);
        if (XPending(dpy)) { tv.tv_sec = 0; tv.tv_usec = 0; }
        if (select((bfd > xfd ? bfd : xfd) + 1, &fds, NULL, NULL, &tv) < 0)
            FD_ZERO(&fds); /* interrupted by a signal */
        if (quit)
            break;

        while (XPending(dpy)) {
            XEvent e;
            XNextEvent(dpy, &e);
            on_xevent(&e);
        }

        if (FD_ISSET(bfd, &fds)) {
            ssize_t r = read(bfd, lbuf + llen, sizeof lbuf - 1 - llen);
            if (r <= 0)
                break; /* bspwm went away */
            llen += (size_t)r;
            char *s = lbuf, *nl;
            while ((nl = memchr(s, '\n', llen - (size_t)(s - lbuf)))) {
                *nl = 0;
                on_event(s);
                s = nl + 1;
            }
            llen -= (size_t)(s - lbuf);
            memmove(lbuf, s, llen);
            if (llen >= sizeof lbuf - 1) llen = 0;
        }

        t = now();
        /* hidden windows that bspwm never managed */
        for (int i = 0; i < MAX_PENDING; i++)
            if (pending[i].id && t >= pending[i].deadline) {
                reveal_window(pending[i].id);
                pending[i].id = 0;
            }

        /* open effects waiting for the window to draw */
        for (int i = 0; i < MAX_CACHE; i++) {
            Cache *c = &cache[i];
            if (!c->id || !c->opening || t < c->open_due) continue;
            snapshot(c);
            if ((!c->pix || is_blank(c)) && ++c->tries < OPEN_TRIES) {
                c->open_due = t + OPEN_RETRY;
                continue;
            }
            c->opening = 0;
            if (!c->pix || is_blank(c) || !start_anim(c, 1))
                reveal_window(c->id);
        }

        /* scheduled + periodic snapshots */
        for (int i = 0; i < MAX_CACHE; i++) {
            Cache *c = &cache[i];
            if (!c->id || c->opening) continue;
            if ((c->due && t >= c->due) ||
                (c->id == focused && t - c->last >= FOCUS_REFRESH))
                snapshot(c);
        }
        if (t - last_all >= ALL_REFRESH) {
            last_all = t;
            for (int i = 0; i < MAX_CACHE; i++)
                if (cache[i].id && cache[i].id != focused)
                    cache[i].due = t + 0.05 * i;
        }

        /* animations */
        if (animating && t >= next_frame) {
            for (int i = 0; i < MAX_ANIMS; i++) {
                Anim *an = &anims[i];
                if (!an->active) continue;
                if (an->open && !an->revealed && t >= an->end) {
                    reveal_window(an->client);
                    an->revealed = 1;
                }
                if (t >= an->done) { anim_free(an); continue; }
                draw(an, t - an->t0);
            }
            XSync(dpy, False);
            next_frame = t + 1.0 / FPS;
        } else if (!animating) {
            next_frame = 0;
        }
    }

    cleanup();
    return 0;
}
