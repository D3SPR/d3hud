// d3touchbar: the Touch Bar's display, touch and Fn key.
//
// Draws what D3HUD sends over a Unix socket and sends touches back. Without
// D3HUD (login screen, tty) it shows F1-F12. See docs/D3HUD.md.
//
// Client to daemon, one command per line:
//   F [roll]                              start a frame; roll slides it in
//   R x y w h rrggbbaa                    rectangle
//   T x size weight align rrggbbaa text   text, centred vertically (align l c r)
//   Y x y size weight align rrggbbaa text text, centred on y
//   I x size rrggbbaa hex                 Phosphor icon by codepoint
//   C x w                                 clip to a span; C alone resets
//   E                                     show the frame
//   B 0|1|2                               backlight: off, dim, on
// Daemon to client:
//   down x | move x | up x | fn | fn2 | frow 0|1

#define _GNU_SOURCE
#include <cairo.h>
#include <dirent.h>
#include <drm_fourcc.h>
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <poll.h>
#include <pwd.h>
#include <signal.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

enum { W = 2008, H = 60, LINE = 2048 };
enum { ROLL_MS = 280, TAP_MS = 300, WAKE_MS = 60000, SHIFT_MS = 120000, SHIFT_PX = 6 };

static int card = -1, touch = -1, kbd = -1, uin = -1, light = -1, lsock = -1, client = -1;
static const char *png;

static cairo_surface_t *shown, *next, *frow, *comp;
static cairo_t *cr;                 // open while a client frame is being built
static cairo_font_options_t *font_opts;
static int next_roll;
static bool have_frame, fmode, pending;

static uint32_t *fb_map, shadow[W * H];
static uint32_t fb_id, fb_pitch;

static long long now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000LL + t.tv_nsec / 1000000;
}

static void die(const char *what) {
    fprintf(stderr, "%s: %s\n", what, strerror(errno));
    exit(1);
}

// ---------------------------------------------------------------- devices

static int open_input(const char *want, int key) {
    DIR *d = opendir("/dev/input");
    if (!d) return -1;
    struct dirent *e;
    int found = -1;
    while (found < 0 && (e = readdir(d))) {
        if (strncmp(e->d_name, "event", 5)) continue;
        char path[300], name[128] = "";
        snprintf(path, sizeof path, "/dev/input/%s", e->d_name);
        int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0) continue;
        uint8_t keys[KEY_CNT / 8 + 1] = {0};
        ioctl(fd, EVIOCGNAME(sizeof name), name);
        ioctl(fd, EVIOCGBIT(EV_KEY, sizeof keys), keys);
        if (!strcmp(name, want) && (keys[key / 8] >> (key % 8) & 1)) found = fd;
        else close(fd);
    }
    closedir(d);
    return found;
}

// The kernel hands this fd only Fn and the keys Fn turns the arrows and
// backspace into; nothing else typed ever reaches the process. Mask sizes are
// whole longs.
static void mask_keyboard(void) {
    static const int allowed[] = {KEY_FN, KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN, KEY_DELETE, KEY_INSERT};
    uint8_t bits[KEY_CNT / 8] = {0}, none[64] = {0};
    for (size_t i = 0; i < sizeof allowed / sizeof *allowed; i++) bits[allowed[i] / 8] |= 1 << (allowed[i] % 8);
    struct input_mask m = {.type = EV_KEY, .codes_size = sizeof bits, .codes_ptr = (uintptr_t)bits};
    if (ioctl(kbd, EVIOCSMASK, &m) < 0) die("masking the keyboard");
    static const int rest[] = {EV_MSC, EV_REL, EV_ABS, EV_LED, EV_SW};
    for (size_t i = 0; i < sizeof rest / sizeof *rest; i++) {
        struct input_mask z = {.type = rest[i], .codes_size = sizeof none, .codes_ptr = (uintptr_t)none};
        if (ioctl(kbd, EVIOCSMASK, &z) < 0 && errno != EINVAL) die("masking the keyboard");
    }
}

static void open_uinput(void) {
    uin = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
    if (uin < 0) die("/dev/uinput");
    struct uinput_setup s = {.id = {.bustype = BUS_VIRTUAL}};
    strcpy(s.name, "d3touchbar function keys");
    ioctl(uin, UI_SET_EVBIT, EV_KEY);
    for (int i = 0; i < 12; i++) ioctl(uin, UI_SET_KEYBIT, i < 10 ? KEY_F1 + i : KEY_F11 + i - 10);
    if (ioctl(uin, UI_DEV_SETUP, &s) < 0 || ioctl(uin, UI_DEV_CREATE) < 0) die("uinput");
}

static void press_f(int i, int down) {
    if (uin < 0) return;
    struct input_event ev[2] = {
        {.type = EV_KEY, .code = i < 10 ? KEY_F1 + i : KEY_F11 + i - 10, .value = down},
        {.type = EV_SYN, .code = SYN_REPORT}};
    if (write(uin, ev, sizeof ev) < 0) perror("uinput");
}

static void open_display(void) {
    for (int i = 0; i < 8 && card < 0; i++) {
        char path[64];
        snprintf(path, sizeof path, "/dev/dri/card%d", i);
        int fd = open(path, O_RDWR | O_CLOEXEC);
        if (fd < 0) continue;
        drmVersion *v = drmGetVersion(fd);
        if (v && !strcmp(v->name, "appletbdrm")) card = fd;
        else close(fd);
        if (v) drmFreeVersion(v);
    }
    if (card < 0) { errno = ENODEV; die("no appletbdrm display"); }
    if (!drmIsMaster(card) && drmSetMaster(card) < 0) die("drm master");

    drmModeRes *res = drmModeGetResources(card);
    if (!res || res->count_connectors < 1 || res->count_crtcs < 1) { errno = ENODEV; die("drm resources"); }
    drmModeConnector *con = drmModeGetConnector(card, res->connectors[0]);
    if (!con || con->count_modes < 1) { errno = ENODEV; die("drm connector"); }
    drmModeModeInfo mode = con->modes[0];
    if (mode.hdisplay != H || mode.vdisplay != W) {
        fprintf(stderr, "unexpected mode %dx%d\n", mode.hdisplay, mode.vdisplay);
        exit(1);
    }
    struct drm_mode_create_dumb c = {.width = H, .height = W, .bpp = 32};
    if (drmIoctl(card, DRM_IOCTL_MODE_CREATE_DUMB, &c) < 0) die("dumb buffer");
    uint32_t h[4] = {c.handle}, p[4] = {c.pitch}, o[4] = {0};
    if (drmModeAddFB2(card, H, W, DRM_FORMAT_XRGB8888, h, p, o, &fb_id, 0) < 0) die("framebuffer");
    struct drm_mode_map_dumb m = {.handle = c.handle};
    if (drmIoctl(card, DRM_IOCTL_MODE_MAP_DUMB, &m) < 0) die("map");
    fb_map = mmap(NULL, c.size, PROT_READ | PROT_WRITE, MAP_SHARED, card, m.offset);
    if (fb_map == MAP_FAILED) die("mmap");
    memset(fb_map, 0, c.size);
    fb_pitch = c.pitch / 4;
    if (drmModeSetCrtc(card, res->crtcs[0], fb_id, 0, 0, &con->connector_id, 1, &mode) < 0) die("set crtc");
    drmModeFreeConnector(con);
    drmModeFreeResources(res);
}

static void set_light(int level) {
    static int last = -1;
    if (light < 0 || level == last) return;
    char c = '0' + level;
    if (pwrite(light, &c, 1, 0) < 0) perror("backlight");
    last = level;
}

// ---------------------------------------------------------------- showing

// Slow sideways drift, so nothing sits on the same OLED pixels for hours.
static int drift(void) {
    int s = now_ms() / SHIFT_MS % (2 * SHIFT_PX);
    return (s < SHIFT_PX ? s : 2 * SHIFT_PX - s) - SHIFT_PX / 2;
}

// Bytes the driver puts in one USB transfer for these clips.
static int transfer_size(const drmModeClip *clip, int n) {
    int size = 48 + 80;
    for (int i = 0; i < n; i++) size += 12 + (clip[i].y2 - clip[i].y1) * H * 3;
    return (size + 15) / 16 * 16;
}

// The panel can't see the end of a transfer that fills its last 512-byte
// packet and stops answering, so those get a wider clip.
static void pad_transfer(drmModeClip *clip, int n) {
    while (n && transfer_size(clip, n) % 512 == 0) {
        if (clip[0].y1 > 0) clip[0].y1--;
        else if (clip[n - 1].y2 < W) clip[n - 1].y2++;
        else return;
    }
}

// Copies comp to the panel, which is mounted sideways, sending only the
// spans that changed.
static void flush_display(void) {
    cairo_surface_flush(comp);
    if (png) { cairo_surface_write_to_png(comp, png); return; }
    const uint32_t *src = (const uint32_t *)cairo_image_surface_get_data(comp);
    int stride = cairo_image_surface_get_stride(comp) / 4;
    drmModeClip clip[8];
    int n = 0, last = -1000;
    for (int x = 0; x < W; x++) {
        bool diff = false;
        for (int y = 0; y < H; y++) {
            uint32_t px = src[y * stride + x] & 0xffffff;
            if (shadow[x * H + y] == px) continue;
            shadow[x * H + y] = px;
            fb_map[x * fb_pitch + (H - 1 - y)] = px;
            diff = true;
        }
        if (!diff) continue;
        if (n && (x - last < 48 || n == 8)) clip[n - 1].y2 = x + 1;
        else clip[n++] = (drmModeClip){.x1 = 0, .y1 = x, .x2 = H, .y2 = x + 1};
        last = x;
    }
    pad_transfer(clip, n);
    if (n && drmModeDirtyFB(card, fb_id, clip, n) < 0) die("dirty");
}

static void compose(cairo_surface_t *a, double ay, cairo_surface_t *b, double by) {
    cairo_t *c = cairo_create(comp);
    cairo_set_source_rgb(c, 0, 0, 0);
    cairo_paint(c);
    int dx = drift();
    if (a) { cairo_set_source_surface(c, a, dx, ay); cairo_paint(c); }
    if (b) { cairo_set_source_surface(c, b, dx, by); cairo_paint(c); }
    cairo_destroy(c);
    flush_display();
}

static cairo_surface_t *current(void) { return fmode || !have_frame ? frow : shown; }

static void roll(cairo_surface_t *from, cairo_surface_t *to, int dir) {
    long long t0 = now_ms();
    for (;;) {
        double t = (now_ms() - t0) / (double)ROLL_MS;
        if (t >= 1) break;
        double e = 1 - (1 - t) * (1 - t) * (1 - t);
        compose(from, -dir * e * H, to, dir * (1 - e) * H);
        usleep(12000);
    }
    compose(to, 0, NULL, 0);
}

static void swap_frame(void) {
    cairo_surface_t *t = shown;
    shown = next;
    next = t;
}

static void present(void) {
    pending = false;
    bool first = !have_frame;
    have_frame = true;
    swap_frame();
    if (fmode) return;
    if (first) roll(frow, shown, 1);
    else if (next_roll) roll(next, shown, next_roll);
    else compose(shown, 0, NULL, 0);
    next_roll = 0;
}

// ---------------------------------------------------------------- drawing

static void colour(cairo_t *c, uint32_t v) {
    cairo_set_source_rgba(c, (v >> 24) / 255.0, (v >> 16 & 255) / 255.0, (v >> 8 & 255) / 255.0, (v & 255) / 255.0);
}

static void text(cairo_t *c, const char *face, double x, double y, double size, int weight, char align, const char *s) {
    cairo_select_font_face(c, face, CAIRO_FONT_SLANT_NORMAL, weight >= 600 ? CAIRO_FONT_WEIGHT_BOLD : CAIRO_FONT_WEIGHT_NORMAL);
    cairo_set_font_size(c, size);
    cairo_set_font_options(c, font_opts);
    cairo_text_extents_t e;
    cairo_text_extents(c, s, &e);
    if (align == 'c') x -= e.x_advance / 2;
    else if (align == 'r') x -= e.x_advance;
    cairo_move_to(c, x, y);
    cairo_show_text(c, s);
}

static void mono(cairo_t *c, double x, double y, double size, int weight, char align, const char *s) {
    text(c, "JetBrains Mono", x, y + size * 0.365, size, weight, align, s);
}

static void draw_frow(int hit) {
    cairo_t *c = cairo_create(frow);
    cairo_set_source_rgb(c, 0, 0, 0);
    cairo_paint(c);
    for (int i = 0; i < 12; i++) {
        double x = i / 4 * 688 + i % 4 * 160 + 8, w = 152;
        if (i == hit) { colour(c, 0xd5d8d2ff); cairo_rectangle(c, x, 0, w, H); cairo_fill(c); }
        char num[4];
        snprintf(num, sizeof num, "%d", i + 1);
        double tw = 18 * (1 + strlen(num)), tx = x + (w - tw) / 2;
        colour(c, i == hit ? 0x0b0c0bff : 0x80857cff);
        mono(c, tx, 30, 30, 400, 'l', "F");
        colour(c, i == hit ? 0x0b0c0bff : 0xd5d8d2ff);
        mono(c, tx + 18, 30, 30, 700, 'l', num);
    }
    cairo_destroy(c);
}

static int frow_at(int x) {
    int g = x / 688, r = (x - g * 688 - 8) / 160;
    return g < 3 && x - g * 688 >= 8 && r < 4 ? g * 4 + r : -1;
}

// ---------------------------------------------------------------- client

static void drop_client(void);
static int have;                    // bytes of an unfinished line

static void tell(const char *fmt, ...) {
    if (client < 0) return;
    char b[64];
    va_list a;
    va_start(a, fmt);
    int n = vsnprintf(b, sizeof b, fmt, a);
    va_end(a);
    if (send(client, b, n, MSG_NOSIGNAL | MSG_DONTWAIT) < 0 && errno != EAGAIN) drop_client();
}

static void set_fmode(bool on) {
    if (on == fmode) return;
    cairo_surface_t *from = current();
    fmode = on;
    draw_frow(-1);
    if (current() != from) roll(from, current(), on ? 1 : -1);
    tell("frow %d\n", on);
}

static long long wake_until;
static int want_light = 2;

static void apply_light(void) { set_light(now_ms() < wake_until ? 2 : want_light); }

static void drop_client(void) {
    if (client < 0) return;
    close(client);
    client = -1;
    have = 0;
    if (cr) { cairo_destroy(cr); cr = NULL; }
    pending = false;
    want_light = 2;
    next_roll = 0;
    cairo_surface_t *from = current();
    have_frame = fmode = false;
    draw_frow(-1);
    if (from != frow) roll(from, frow, -1);
    wake_until = now_ms() + WAKE_MS;
    apply_light();
}

static bool sane(double v) { return v > -8192 && v < 8192; }

static void command(char *l) {
    double x, y, w, h, size;
    unsigned v, cp;
    int weight, n = 0;
    char align;
    switch (l[0]) {
    case 'F':
        if (cr) cairo_destroy(cr);
        // an unshown frame's slide carries over to the one replacing it
        int r = atoi(l + 1);
        if (r) next_roll = r > 0 ? 1 : -1;
        pending = false;
        cr = cairo_create(next);
        cairo_set_source_rgb(cr, 0, 0, 0);
        cairo_paint(cr);
        break;
    case 'E':
        if (!cr) break;
        pending = cairo_status(cr) == CAIRO_STATUS_SUCCESS;
        cairo_destroy(cr);
        cr = NULL;
        break;
    case 'B':
        n = atoi(l + 1);
        want_light = n < 0 ? 0 : n > 2 ? 2 : n;
        if (want_light == 2) wake_until = 0;
        apply_light();
        break;
    case 'R':
        if (cr && sscanf(l + 1, "%lf %lf %lf %lf %x", &x, &y, &w, &h, &v) == 5 && sane(x) && sane(y) && sane(w) && sane(h)) {
            colour(cr, v);
            cairo_rectangle(cr, x, y, w, h);
            cairo_fill(cr);
        }
        break;
    case 'T':
        if (cr && sscanf(l + 1, "%lf %lf %d %c %x %n", &x, &size, &weight, &align, &v, &n) == 5 && n && sane(x) && size > 1 && size < 100) {
            colour(cr, v);
            mono(cr, x, 30, size, weight, align, l + 1 + n);
        }
        break;
    case 'Y':
        if (cr && sscanf(l + 1, "%lf %lf %lf %d %c %x %n", &x, &y, &size, &weight, &align, &v, &n) == 6 && n && sane(x) && sane(y) && size > 1 && size < 100) {
            colour(cr, v);
            mono(cr, x, y, size, weight, align, l + 1 + n);
        }
        break;
    case 'I':
        if (cr && sscanf(l + 1, "%lf %lf %x %x", &x, &size, &v, &cp) == 4 && sane(x) && size > 1 && size < 100 && cp >= 0xe000 && cp <= 0xf8ff) {
            char u[4] = {0xe0 | cp >> 12, 0x80 | (cp >> 6 & 63), 0x80 | (cp & 63), 0};
            colour(cr, v);
            cairo_text_extents_t e;
            cairo_select_font_face(cr, "Phosphor", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
            cairo_set_font_size(cr, size);
            cairo_text_extents(cr, u, &e);
            cairo_move_to(cr, x - e.x_bearing + (size - e.width) / 2, 30 - e.y_bearing - e.height / 2);
            cairo_show_text(cr, u);
        }
        break;
    case 'C':
        if (!cr) break;
        cairo_reset_clip(cr);
        if (sscanf(l + 1, "%lf %lf", &x, &w) == 2 && sane(x) && sane(w)) {
            cairo_rectangle(cr, x, 0, w, H);
            cairo_clip(cr);
        }
        break;
    }
}

static void read_client(void) {
    static char buf[65536];
    ssize_t r = recv(client, buf + have, sizeof buf - have - 1, MSG_DONTWAIT);
    if (r == 0 || (r < 0 && errno != EAGAIN)) { drop_client(); return; }
    if (r < 0) return;
    have += r;
    char *p = buf, *nl;
    while ((nl = memchr(p, '\n', have - (p - buf)))) {
        *nl = 0;
        if (nl - p < LINE) command(p);
        p = nl + 1;
    }
    have -= p - buf;
    memmove(buf, p, have);
    if (have >= (int)sizeof buf - 1) { drop_client(); }
}

// ---------------------------------------------------------------- touch, Fn

static struct input_absinfo absx;

static int touch_x(int raw) {
    if (absx.maximum <= absx.minimum) return 0;
    double x = (double)(raw - absx.minimum) / (absx.maximum - absx.minimum) * (W - 1) - drift();
    return x < 0 ? 0 : x > W - 1 ? W - 1 : (int)x;
}

// One finger: the kernel's single-touch emulation already tracks the first.
static void on_touch(int state, int x) {
    static bool swallow;
    static int fkey = -1;
    if (state == 1) {
        swallow = want_light == 0 && now_ms() >= wake_until;
        wake_until = now_ms() + WAKE_MS;
        apply_light();
    }
    if (swallow) return;
    if (fkey >= 0 && state == 0) {
        press_f(fkey, 0);
        fkey = -1;
        draw_frow(-1);
        if (current() == frow) compose(frow, 0, NULL, 0);
        return;
    }
    if (current() == frow) {
        if (state != 1) return;
        fkey = frow_at(x);
        if (fkey < 0) return;
        press_f(fkey, 1);
        draw_frow(fkey);
        compose(frow, 0, NULL, 0);
        return;
    }
    if (fkey >= 0) return;
    tell("%s %d\n", state == 1 ? "down" : state == 2 ? "move" : "up", x);
}

static void read_touch(void) {
    static int raw, down, was;
    struct input_event ev[64];
    ssize_t r;
    while ((r = read(touch, ev, sizeof ev)) > 0)
        for (size_t i = 0; i < r / sizeof *ev; i++) {
            if (ev[i].type == EV_ABS && ev[i].code == ABS_X) raw = ev[i].value;
            else if (ev[i].type == EV_KEY && ev[i].code == BTN_TOUCH) down = ev[i].value;
            else if (ev[i].type == EV_SYN && ev[i].code == SYN_REPORT) {
                static int lastx;
                int x = touch_x(raw);
                if (down && !was) on_touch(1, x);
                else if (!down && was) on_touch(0, x);
                else if (down && x != lastx) on_touch(2, x);
                was = down;
                lastx = x;
            }
        }
    if (r < 0 && errno != EAGAIN) die("touch");
}

static void fn_tap(long long t) {
    static long long last;
    wake_until = now_ms() + WAKE_MS;
    apply_light();
    if (fmode) { last = 0; set_fmode(false); return; }
    if (client < 0) return;
    if (t - last < TAP_MS) { last = 0; tell("fn2\n"); set_fmode(true); return; }
    last = t;
    tell("fn\n");
}

// A tap is Fn down and up again quickly with nothing else in between.
static void read_kbd(void) {
    static long long at;
    struct input_event ev[32];
    ssize_t r;
    while ((r = read(kbd, ev, sizeof ev)) > 0)
        for (size_t i = 0; i < r / sizeof *ev; i++) {
            if (ev[i].type != EV_KEY) continue;
            long long t = ev[i].input_event_sec * 1000LL + ev[i].input_event_usec / 1000;
            if (ev[i].code != KEY_FN) at = 0;
            else if (ev[i].value == 1) at = t;
            else if (ev[i].value == 0) {
                if (at && t - at < TAP_MS) fn_tap(t);
                at = 0;
            }
        }
    if (r < 0 && errno != EAGAIN) die("keyboard");
}

// Test input on stdin: "down x", "move x", "up x", "fn".
static void read_test(void) {
    char b[256];
    ssize_t r = read(0, b, sizeof b - 1);
    if (r <= 0) exit(0);
    b[r] = 0;
    for (char *l = strtok(b, "\n"); l; l = strtok(NULL, "\n")) {
        int x = 0;
        if (!strcmp(l, "fn")) fn_tap(now_ms());
        else if (sscanf(l, "down %d", &x) == 1) on_touch(1, x);
        else if (sscanf(l, "move %d", &x) == 1) on_touch(2, x);
        else if (sscanf(l, "up %d", &x) == 1) on_touch(0, x);
    }
}

// ---------------------------------------------------------------- main

static uid_t owner_uid;

static void listen_at(const char *path) {
    struct sockaddr_un a = {.sun_family = AF_UNIX};
    if (strlen(path) >= sizeof a.sun_path) { errno = ENAMETOOLONG; die(path); }
    strcpy(a.sun_path, path);
    unlink(path);
    lsock = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
    mode_t m = umask(0177);
    if (lsock < 0 || bind(lsock, (void *)&a, sizeof a) < 0 || listen(lsock, 2) < 0) die(path);
    umask(m);
}

static void accept_client(void) {
    int fd = accept4(lsock, NULL, NULL, SOCK_CLOEXEC);
    if (fd < 0) return;
    struct ucred u;
    socklen_t n = sizeof u;
    if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &u, &n) < 0 || u.uid != owner_uid) { close(fd); return; }
    drop_client();
    client = fd;
    tell("frow %d\n", fmode);
}

static void drop_root(void) {
    struct passwd *n = getpwnam("nobody");
    if (!n || setgroups(0, NULL) < 0 || setresgid(n->pw_gid, n->pw_gid, n->pw_gid) < 0
        || setresuid(n->pw_uid, n->pw_uid, n->pw_uid) < 0) die("dropping root");
}

int main(int argc, char **argv) {
    const char *sock = "/run/d3touchbar/sock", *user = NULL;
    for (int i = 1; i + 1 < argc; i += 2) {
        if (!strcmp(argv[i], "--user")) user = argv[i + 1];
        else if (!strcmp(argv[i], "--socket")) sock = argv[i + 1];
        else if (!strcmp(argv[i], "--png")) png = argv[i + 1];
    }
    signal(SIGPIPE, SIG_IGN);
    cairo_surface_t **s[] = {&shown, &next, &frow, &comp};
    for (int i = 0; i < 4; i++) *s[i] = cairo_image_surface_create(CAIRO_FORMAT_RGB24, W, H);

    // unhinted advances: text is exactly 0.6 em per character wide
    font_opts = cairo_font_options_create();
    cairo_font_options_set_hint_metrics(font_opts, CAIRO_HINT_METRICS_OFF);
    cairo_font_options_set_hint_style(font_opts, CAIRO_HINT_STYLE_SLIGHT);
    cairo_font_options_set_antialias(font_opts, CAIRO_ANTIALIAS_GRAY);

    listen_at(sock);
    if (png) {
        owner_uid = getuid();
    } else {
        struct passwd *p = user ? getpwnam(user) : NULL;
        if (!p) { fprintf(stderr, "usage: d3touchbar --user NAME\n"); return 2; }
        owner_uid = p->pw_uid;
        if (chown(sock, p->pw_uid, p->pw_gid) < 0) die("chown");
        open_display();
        touch = open_input("Apple Inc. Touch Bar Display Touchpad", BTN_TOUCH);
        if (touch < 0) { errno = ENODEV; die("no Touch Bar touch input"); }
        if (ioctl(touch, EVIOCGABS(ABS_X), &absx) < 0) die("touch range");
        if (ioctl(touch, EVIOCGRAB, 1) < 0) die("touch grab");
        kbd = open_input("Apple Inc. Apple Internal Keyboard / Trackpad", KEY_FN);
        if (kbd < 0) { errno = ENODEV; die("no internal keyboard"); }
        mask_keyboard();
        int mono_clock = CLOCK_MONOTONIC;
        ioctl(kbd, EVIOCSCLOCKID, &mono_clock);
        light = open("/sys/class/backlight/appletb_backlight/brightness", O_WRONLY | O_CLOEXEC);
        if (light < 0) perror("backlight");
        open_uinput();
        drop_root();
    }
    draw_frow(-1);
    compose(frow, 0, NULL, 0);
    wake_until = now_ms() + WAKE_MS;
    apply_light();

    int dx = drift();
    for (;;) {
        struct pollfd p[] = {{lsock, POLLIN, 0}, {client, POLLIN, 0}, {touch, POLLIN, 0}, {kbd, POLLIN, 0}, {png ? 0 : -1, POLLIN, 0}};
        long long t = now_ms(), wait = SHIFT_MS;
        if (client < 0) want_light = t < wake_until ? 2 : t < wake_until + WAKE_MS ? 1 : 0;
        apply_light();
        if (t < wake_until) wait = wake_until - t;
        else if (client < 0 && t < wake_until + WAKE_MS) wait = wake_until + WAKE_MS - t;
        if (poll(p, 5, wait + 1) < 0 && errno != EINTR) die("poll");
        if (p[2].revents & (POLLERR | POLLHUP) || p[3].revents & (POLLERR | POLLHUP)) { errno = ENODEV; die("input gone"); }
        if (p[2].revents) read_touch();
        if (p[3].revents) read_kbd();
        if (p[4].revents) read_test();
        if (p[1].revents && client == p[1].fd) read_client();
        if (p[0].revents) accept_client();
        if (pending) present();
        if (drift() != dx) { dx = drift(); compose(current(), 0, NULL, 0); }
    }
}
