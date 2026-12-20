// Frame API from miniaudio.h in malgo v0.11.24 (public domain).
// Update these declarations in lockstep with the pinned malgo module.
#include <stdint.h>
#define MA_DR_MP3_MAX_PCM_FRAMES_PER_MP3_FRAME  1152
#define MA_DR_MP3_MAX_SAMPLES_PER_FRAME         (MA_DR_MP3_MAX_PCM_FRAMES_PER_MP3_FRAME*2)
typedef struct
{
    int frame_bytes, channels, sample_rate, layer, bitrate_kbps;
} ma_dr_mp3dec_frame_info;
typedef struct
{
    float mdct_overlap[2][9*32], qmf_state[15*2*32];
    int reserv, free_format_bytes;
    uint8_t header[4], reserv_buf[511];
} ma_dr_mp3dec;
void ma_dr_mp3dec_init(ma_dr_mp3dec *dec);
int ma_dr_mp3dec_decode_frame(ma_dr_mp3dec *dec, const uint8_t *mp3, int mp3_bytes, void *pcm, ma_dr_mp3dec_frame_info *info);
