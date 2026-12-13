/*
 * Decode a file's video stream with a named decoder through the libavcodec API,
 * the way players do, and report the frames and their times.
 *
 *   apitest FILE DECODER [vpcc] [nopts]
 *
 *   vpcc   set a 12-byte vpcC record as extradata (what Firefox does for VP9)
 *   nopts  drop every packet's PTS, keep its DTS (what VLC sends for MP4
 *          files without a ctts box)
 *
 * Prints: frames, first frame time, frames without any time.
 */
#include <stdio.h>
#include <string.h>
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libavutil/mem.h>

int main(int argc, char **argv)
{
    AVFormatContext *fmt = NULL;
    const AVCodec *codec;
    AVCodecContext *ctx;
    AVPacket *pkt = av_packet_alloc();
    AVFrame *frame = av_frame_alloc();
    int vpcc = 0, nopts = 0, idx, ret, frames = 0, notime = 0;
    int64_t first = AV_NOPTS_VALUE;

    if (argc < 3) {
        fprintf(stderr, "usage: %s FILE DECODER [vpcc] [nopts]\n", argv[0]);
        return 2;
    }
    for (int i = 3; i < argc; i++) {
        vpcc  |= !strcmp(argv[i], "vpcc");
        nopts |= !strcmp(argv[i], "nopts");
    }
    av_log_set_level(AV_LOG_ERROR);
    if (avformat_open_input(&fmt, argv[1], NULL, NULL) < 0 ||
        avformat_find_stream_info(fmt, NULL) < 0)
        return 1;
    idx = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    codec = avcodec_find_decoder_by_name(argv[2]);
    if (idx < 0 || !codec)
        return 1;
    ctx = avcodec_alloc_context3(codec);
    avcodec_parameters_to_context(ctx, fmt->streams[idx]->codecpar);
    ctx->pkt_timebase = fmt->streams[idx]->time_base;
    if (vpcc) {
        /* vpcC v1: profile 0, level 4.0, 8 bit, 4:2:0, BT.709, limited range */
        static const uint8_t rec[12] = { 1, 0, 0, 0, 0, 40, 0x82, 1, 1, 1, 0, 0 };
        av_freep(&ctx->extradata);
        ctx->extradata = av_mallocz(sizeof(rec) + AV_INPUT_BUFFER_PADDING_SIZE);
        memcpy(ctx->extradata, rec, sizeof(rec));
        ctx->extradata_size = sizeof(rec);
    }
    if ((ret = avcodec_open2(ctx, codec, NULL)) < 0) {
        printf("open failed: %s\n", av_err2str(ret));
        return 1;
    }
    for (;;) {
        int eof = av_read_frame(fmt, pkt) < 0;
        if (!eof && pkt->stream_index != idx) {
            av_packet_unref(pkt);
            continue;
        }
        if (!eof && nopts)
            pkt->pts = AV_NOPTS_VALUE;
        avcodec_send_packet(ctx, eof ? NULL : pkt);
        av_packet_unref(pkt);
        while ((ret = avcodec_receive_frame(ctx, frame)) >= 0) {
            int64_t t = frame->best_effort_timestamp;
            if (t == AV_NOPTS_VALUE)
                notime++;
            else if (first == AV_NOPTS_VALUE)
                first = t;
            frames++;
            av_frame_unref(frame);
        }
        if (ret == AVERROR_EOF || (eof && ret != AVERROR(EAGAIN)))
            break;
    }
    printf("frames %d, first at %.3f s, without time %d\n", frames,
           first == AV_NOPTS_VALUE ? -1.0 : first * av_q2d(fmt->streams[idx]->time_base),
           notime);
    avcodec_free_context(&ctx);
    avformat_close_input(&fmt);
    return 0;
}
