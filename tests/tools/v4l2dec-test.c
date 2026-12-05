// SPDX-License-Identifier: GPL-2.0-only
// Copyright 2026 The gentoo-radxa-orion-o6n authors
// v4l2dec-test: decode a file's video with an ffmpeg *_v4l2m2m decoder the way
// Firefox does (get_format picks DRM_PRIME, one packet in, then drain frames),
// and print when the first frame comes out. Used for the Firefox VP9 start
// delay.
// Build: gcc -O2 -o v4l2dec-test v4l2dec-test.c $(pkg-config --cflags --libs libavformat libavcodec libavutil)
// Use:   v4l2dec-test FILE [drm|nv12] [vpcc]   (vpcc: add Firefox's VP9 extradata)
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/pixdesc.h>
#include <stdio.h>
#include <string.h>

static int want_drm = 1;

static enum AVPixelFormat get_fmt(AVCodecContext *c, const enum AVPixelFormat *f)
{
    for (const enum AVPixelFormat *p = f; *p != AV_PIX_FMT_NONE; p++)
        if (want_drm ? *p == AV_PIX_FMT_DRM_PRIME : *p != AV_PIX_FMT_DRM_PRIME)
            return *p;
    return f[0];
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        fprintf(stderr, "usage: %s FILE [drm|nv12]\n", argv[0]);
        return 2;
    }
    if (argc > 2 && !strcmp(argv[2], "nv12"))
        want_drm = 0;

    AVFormatContext *fmt = NULL;
    if (avformat_open_input(&fmt, argv[1], NULL, NULL) < 0 || avformat_find_stream_info(fmt, NULL) < 0)
        return 1;
    int si = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    if (si < 0)
        return 1;
    AVStream *st = fmt->streams[si];

    char name[64];
    snprintf(name, sizeof(name), "%s_v4l2m2m", avcodec_get_name(st->codecpar->codec_id));
    const AVCodec *codec = avcodec_find_decoder_by_name(name);
    if (!codec) {
        fprintf(stderr, "no decoder %s\n", name);
        return 1;
    }
    AVCodecContext *c = avcodec_alloc_context3(codec);
    avcodec_parameters_to_context(c, st->codecpar);
    c->pkt_timebase = st->time_base;
    if (argc > 3 && !strcmp(argv[3], "vpcc")) {
        // what Firefox's VPXChangeMonitor puts in the extradata for VP9: a vpcC box
        // (version 1, profile 0, level 4.0, 8 bit 4:2:0, BT.709, no init data)
        static const uint8_t vpcc[12] = { 1, 0, 0, 0, 0, 40, 0x82, 1, 1, 1, 0, 0 };
        c->extradata = av_mallocz(sizeof(vpcc) + AV_INPUT_BUFFER_PADDING_SIZE);
        memcpy(c->extradata, vpcc, sizeof(vpcc));
        c->extradata_size = sizeof(vpcc);
    }
    c->get_format = get_fmt;
    if (avcodec_open2(c, codec, NULL) < 0)
        return 1;

    AVPacket *pkt = av_packet_alloc();
    AVFrame *frm = av_frame_alloc();
    int in = 0, out = 0;
    int64_t first_pts = AV_NOPTS_VALUE;
    int first_in = -1;

    for (;;) {
        int eof = av_read_frame(fmt, pkt) < 0;
        if (!eof && pkt->stream_index != si) {
            av_packet_unref(pkt);
            continue;
        }
        avcodec_send_packet(c, eof ? NULL : pkt);
        if (!eof)
            in++;
        av_packet_unref(pkt);
        while (avcodec_receive_frame(c, frm) == 0) {
            if (!out++) {
                first_pts = frm->pts;
                first_in = in;
            }
            av_frame_unref(frm);
        }
        if (eof)
            break;
    }
    printf("%s %s: packets %d, frames %d, first frame pts %.3f s after %d packets\n",
           name, av_get_pix_fmt_name(c->pix_fmt), in, out,
           first_pts == AV_NOPTS_VALUE ? -1.0 : first_pts * av_q2d(st->time_base), first_in);
    return 0;
}
