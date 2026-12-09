// SPDX-License-Identifier: GPL-2.0-only
// Copyright 2026 The gentoo-radxa-orion-o6n authors
// v4l2-stride-test: does a V4L2 stateful decoder keep a line length
// (bytesperline) the application asks for on the CAPTURE queue, also after
// the resolution change, and does the hardware really write the picture
// with it?
//
// Talks to the decoder directly (no ffmpeg V4L2 code), decodes the first
// frame of a raw H.264 or HEVC stream into NV12 and compares it with
// ffmpeg's software decoder. Prints the CAPTURE format at four moments:
//   A  S_FMT before decoding (with the requested bytesperline)
//   B  G_FMT after the source-change event (what the driver chose by itself)
//   C  S_FMT after the event (with the requested bytesperline again)
//   D  G_FMT after STREAMON on CAPTURE
// Only 8-bit streams. Changes nothing on the system.
//
// Build: gcc -O2 -Wall -o v4l2-stride-test v4l2-stride-test.c $(pkg-config --cflags --libs libavformat libavcodec libavutil)
// Clip:  ffmpeg -f lavfi -i testsrc2=s=854x480:r=30 -frames:v 30 -c:v libx265 -preset ultrafast
//          -x265-params log-level=none:bframes=0 -pix_fmt yuv420p hevc-854x480.hevc
// Use:   v4l2-stride-test FILE.hevc|FILE.h264 [STRIDE|auto|0] [DEVICE]
//        STRIDE: bytesperline to ask for; auto (default) = width rounded up
//        to 256; 0 = ask for nothing (the driver's own choice).
// Exit:  0 the requested stride was kept and the picture is exact,
//        1 it wasn't or the picture differs, 2 the test couldn't run.
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <linux/videodev2.h>
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>

#define OUT_T V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE
#define CAP_T V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE
#define NOUT 4
#define MAXCAP 32

struct buf {
    void *p[VIDEO_MAX_PLANES];
    size_t len[VIDEO_MAX_PLANES];
};

static int fd;
static struct buf outb[NOUT], capb[MAXCAP];
static AVPacket **pk;
static int npk, next_pk, stopped;

static int xioctl(unsigned long req, void *arg)
{
    int r;
    do
        r = ioctl(fd, req, arg);
    while (r < 0 && errno == EINTR);
    return r;
}

static void fail(const char *what)
{
    fprintf(stderr, "ERROR %s: %s\n", what, strerror(errno));
    exit(2);
}

static void show(const char *label, const struct v4l2_format *f)
{
    const struct v4l2_pix_format_mplane *m = &f->fmt.pix_mp;
    printf("%-34s %.4s %ux%u, %u plane(s):", label, (const char *)&m->pixelformat,
           m->width, m->height, m->num_planes);
    for (int i = 0; i < m->num_planes; i++)
        printf(" [%d] bytesperline %u, sizeimage %u", i, m->plane_fmt[i].bytesperline,
               m->plane_fmt[i].sizeimage);
    printf("\n");
}

static void map_bufs(enum v4l2_buf_type type, struct buf *bufs, int n, int nplanes)
{
    for (int i = 0; i < n; i++) {
        struct v4l2_plane pl[VIDEO_MAX_PLANES] = {0};
        struct v4l2_buffer b = {.type = type, .memory = V4L2_MEMORY_MMAP, .index = i,
                                .m.planes = pl, .length = nplanes};
        if (xioctl(VIDIOC_QUERYBUF, &b))
            fail("QUERYBUF");
        for (int j = 0; j < (int)b.length; j++) {
            bufs[i].len[j] = pl[j].length;
            bufs[i].p[j] = mmap(NULL, pl[j].length, PROT_READ | PROT_WRITE, MAP_SHARED, fd,
                                pl[j].m.mem_offset);
            if (bufs[i].p[j] == MAP_FAILED)
                fail("mmap");
        }
    }
}

// Put the next packet into OUTPUT buffer idx; after the last one, ask the
// decoder to drain.
static void feed(int idx)
{
    if (next_pk >= npk) {
        if (!stopped) {
            struct v4l2_decoder_cmd cmd = {.cmd = V4L2_DEC_CMD_STOP};
            xioctl(VIDIOC_DECODER_CMD, &cmd);
            stopped = 1;
        }
        return;
    }
    AVPacket *p = pk[next_pk];
    if ((size_t)p->size > outb[idx].len[0]) {
        fprintf(stderr, "ERROR packet %d (%d bytes) larger than the OUTPUT buffer\n", next_pk, p->size);
        exit(2);
    }
    memcpy(outb[idx].p[0], p->data, p->size);
    struct v4l2_plane pl = {.bytesused = p->size};
    struct v4l2_buffer b = {.type = OUT_T, .memory = V4L2_MEMORY_MMAP, .index = idx,
                            .m.planes = &pl, .length = 1};
    b.timestamp.tv_usec = next_pk + 1;
    if (xioctl(VIDIOC_QBUF, &b))
        fail("QBUF OUTPUT");
    next_pk++;
}

// Take back the OUTPUT buffers the decoder is done with and refill them.
static void recycle_output(void)
{
    for (;;) {
        struct v4l2_plane pl = {0};
        struct v4l2_buffer b = {.type = OUT_T, .memory = V4L2_MEMORY_MMAP, .m.planes = &pl, .length = 1};
        if (xioctl(VIDIOC_DQBUF, &b))
            return;
        feed(b.index);
    }
}

static int source_changed(void)
{
    struct v4l2_event ev;
    int changed = 0;
    while (xioctl(VIDIOC_DQEVENT, &ev) == 0)
        if (ev.type == V4L2_EVENT_SOURCE_CHANGE)
            changed = 1;
    return changed;
}

static void wait_a_little(void)
{
    struct pollfd pfd = {.fd = fd, .events = POLLIN | POLLOUT | POLLPRI};
    poll(&pfd, 1, 20);
}

// Ask for NV12 in one buffer with the wanted bytesperline (0 = let the driver choose).
static void set_capture(struct v4l2_format *f, unsigned w, unsigned h, unsigned want, const char *label)
{
    memset(f, 0, sizeof(*f));
    f->type = CAP_T;
    f->fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12;
    f->fmt.pix_mp.width = w;
    f->fmt.pix_mp.height = h;
    f->fmt.pix_mp.num_planes = 1;
    f->fmt.pix_mp.plane_fmt[0].bytesperline = want;
    if (xioctl(VIDIOC_S_FMT, f))
        fail(label);
    show(label, f);
}

// Mismatching bytes of the first rows when the VPU's picture is read with stride s.
static long rows_off(const uint8_t *y, unsigned s, const AVFrame *ref, int w, int rows)
{
    long bad = 0;
    for (int r = 0; r < rows; r++)
        for (int c = 0; c < w; c++)
            bad += y[(size_t)r * s + c] != ref->data[0][r * ref->linesize[0] + c];
    return bad;
}

static AVFrame *software_decode(const AVCodecParameters *par)
{
    const AVCodec *dec = avcodec_find_decoder_by_name(par->codec_id == AV_CODEC_ID_HEVC ? "hevc" : "h264");
    AVCodecContext *c = dec ? avcodec_alloc_context3(dec) : NULL;
    if (!c || avcodec_parameters_to_context(c, par) < 0)
        return NULL;
    c->thread_count = 1;
    if (avcodec_open2(c, dec, NULL) < 0)
        return NULL;
    AVFrame *f = av_frame_alloc();
    for (int i = 0; i <= npk; i++) {
        avcodec_send_packet(c, i < npk ? pk[i] : NULL);
        if (avcodec_receive_frame(c, f) == 0)
            return f;
    }
    return NULL;
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: %s FILE.hevc|FILE.h264 [STRIDE|auto|0] [DEVICE]\n", argv[0]);
        return 2;
    }
    const char *dev = argc > 3 ? argv[3] : "/dev/video0";

    AVFormatContext *fmt = NULL;
    if (avformat_open_input(&fmt, argv[1], NULL, NULL) < 0 || avformat_find_stream_info(fmt, NULL) < 0) {
        fprintf(stderr, "ERROR can't read %s\n", argv[1]);
        return 2;
    }
    int si = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    if (si < 0)
        return 2;
    AVCodecParameters *par = fmt->streams[si]->codecpar;
    uint32_t coded;
    if (par->codec_id == AV_CODEC_ID_HEVC)
        coded = V4L2_PIX_FMT_HEVC;
    else if (par->codec_id == AV_CODEC_ID_H264)
        coded = V4L2_PIX_FMT_H264;
    else {
        fprintf(stderr, "ERROR only raw H.264 or HEVC (Annex B, .h264/.hevc)\n");
        return 2;
    }
    int w = par->width, h = par->height;
    unsigned want = (w + 255) & ~255u;
    if (argc > 2 && strcmp(argv[2], "auto"))
        want = strtoul(argv[2], NULL, 0);

    AVPacket *p = av_packet_alloc();
    while (av_read_frame(fmt, p) >= 0) {
        if (p->stream_index == si) {
            pk = realloc(pk, (npk + 1) * sizeof(*pk));
            pk[npk++] = av_packet_clone(p);
        }
        av_packet_unref(p);
    }
    printf("stream: %s %dx%d, %d packets; asking for bytesperline %u%s\n", avcodec_get_name(par->codec_id),
           w, h, npk, want, want ? "" : " (none, the driver chooses)");

    fd = open(dev, O_RDWR | O_NONBLOCK);
    if (fd < 0)
        fail(dev);

    struct v4l2_format of = {.type = OUT_T};
    of.fmt.pix_mp.pixelformat = coded;
    of.fmt.pix_mp.width = w;
    of.fmt.pix_mp.height = h;
    of.fmt.pix_mp.num_planes = 1;
    of.fmt.pix_mp.plane_fmt[0].sizeimage = 2 << 20;
    if (xioctl(VIDIOC_S_FMT, &of))
        fail("S_FMT OUTPUT");

    struct v4l2_format f;
    set_capture(&f, w, h, want, "A  S_FMT before decoding:");

    struct v4l2_event_subscription sub = {.type = V4L2_EVENT_SOURCE_CHANGE};
    if (xioctl(VIDIOC_SUBSCRIBE_EVENT, &sub))
        fail("SUBSCRIBE_EVENT");

    struct v4l2_requestbuffers rb = {.count = NOUT, .type = OUT_T, .memory = V4L2_MEMORY_MMAP};
    if (xioctl(VIDIOC_REQBUFS, &rb) || rb.count < 1)
        fail("REQBUFS OUTPUT");
    int nout = rb.count < NOUT ? rb.count : NOUT;
    map_bufs(OUT_T, outb, nout, 1);
    for (int i = 0; i < nout; i++)
        feed(i);
    int on = OUT_T;
    if (xioctl(VIDIOC_STREAMON, &on))
        fail("STREAMON OUTPUT");

    int changed = 0;
    for (int i = 0; i < 250 && !changed; i++) {
        wait_a_little();
        changed = source_changed();
        recycle_output();
    }
    if (!changed) {
        fprintf(stderr, "ERROR no source-change event within 5 s\n");
        return 2;
    }

    struct v4l2_format got = {.type = CAP_T};
    if (xioctl(VIDIOC_G_FMT, &got))
        fail("G_FMT after the event");
    show("B  G_FMT after the source change:", &got);
    struct v4l2_selection sel = {.type = V4L2_BUF_TYPE_VIDEO_CAPTURE, .target = V4L2_SEL_TGT_COMPOSE};
    if (xioctl(VIDIOC_G_SELECTION, &sel) == 0)
        printf("   visible area: %ux%u at %d,%d\n", sel.r.width, sel.r.height, sel.r.left, sel.r.top);
    unsigned driver_stride = got.fmt.pix_mp.plane_fmt[0].bytesperline;

    set_capture(&f, got.fmt.pix_mp.width, got.fmt.pix_mp.height, want, "C  S_FMT after the source change:");

    struct v4l2_control ctl = {.id = V4L2_CID_MIN_BUFFERS_FOR_CAPTURE};
    int ncap = (xioctl(VIDIOC_G_CTRL, &ctl) == 0 ? ctl.value : 4) + 2;
    if (ncap > MAXCAP)
        ncap = MAXCAP;
    rb = (struct v4l2_requestbuffers){.count = ncap, .type = CAP_T, .memory = V4L2_MEMORY_MMAP};
    if (xioctl(VIDIOC_REQBUFS, &rb) || rb.count < 1)
        fail("REQBUFS CAPTURE");
    ncap = rb.count < MAXCAP ? rb.count : MAXCAP;
    map_bufs(CAP_T, capb, ncap, 1);
    for (int i = 0; i < ncap; i++) {
        struct v4l2_plane pl = {0};
        struct v4l2_buffer b = {.type = CAP_T, .memory = V4L2_MEMORY_MMAP, .index = i, .m.planes = &pl, .length = 1};
        if (xioctl(VIDIOC_QBUF, &b))
            fail("QBUF CAPTURE");
    }
    on = CAP_T;
    if (xioctl(VIDIOC_STREAMON, &on))
        fail("STREAMON CAPTURE");
    if (xioctl(VIDIOC_G_FMT, &got))
        fail("G_FMT after STREAMON");
    show("D  G_FMT after STREAMON:", &got);

    int idx = -1;
    for (int i = 0; i < 250 && idx < 0; i++) {
        wait_a_little();
        recycle_output();
        if (source_changed())
            printf("   another source-change event while decoding\n");
        struct v4l2_plane pl = {0};
        struct v4l2_buffer b = {.type = CAP_T, .memory = V4L2_MEMORY_MMAP, .m.planes = &pl, .length = 1};
        if (xioctl(VIDIOC_DQBUF, &b) == 0 && pl.bytesused > 0)
            idx = b.index;
    }
    if (idx < 0) {
        fprintf(stderr, "ERROR no decoded frame within 5 s\n");
        return 2;
    }

    AVFrame *ref = software_decode(par);
    if (!ref || ref->format != AV_PIX_FMT_YUV420P) {
        fprintf(stderr, "ERROR software reference decode failed or isn't 8-bit 4:2:0\n");
        return 2;
    }

    unsigned s = got.fmt.pix_mp.plane_fmt[0].bytesperline;
    const uint8_t *y = capb[idx].p[0];
    const uint8_t *uv = y + (size_t)s * got.fmt.pix_mp.height;
    long bad_y = rows_off(y, s, ref, w, h), bad_uv = 0;
    for (int r = 0; r < h / 2; r++)
        for (int c = 0; c < w / 2; c++) {
            bad_uv += uv[(size_t)r * s + 2 * c] != ref->data[1][r * ref->linesize[1] + c];
            bad_uv += uv[(size_t)r * s + 2 * c + 1] != ref->data[2][r * ref->linesize[2] + c];
        }
    printf("frame: buffer %d, read with bytesperline %u: %ld of %d luma and %ld of %d chroma bytes differ from software\n",
           idx, s, bad_y, w * h, bad_uv, w * h / 2);
    if (bad_y) {
        unsigned cand[] = {driver_stride, (w + 15) & ~15u, (w + 63) & ~63u, (w + 255) & ~255u, (unsigned)w};
        for (unsigned i = 0; i < sizeof(cand) / sizeof(cand[0]); i++)
            if (cand[i] && (size_t)cand[i] * 16 <= capb[idx].len[0])
                printf("   first 16 rows read with stride %u: %ld bytes differ\n", cand[i],
                       rows_off(y, cand[i], ref, w, 16));
    }

    int kept = !want || s == want;
    int exact = !bad_y && !bad_uv;
    printf("RESULT: requested stride %s, picture %s\n",
           !want ? "not asked" : kept ? "kept" : "NOT kept", exact ? "exact" : "DIFFERS");
    return kept && exact ? 0 : 1;
}
