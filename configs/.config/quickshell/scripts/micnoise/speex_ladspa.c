/*
 * monolith_speex: the SpeexDSP preprocessor (noise suppression, optional AGC and dereverberation) as a mono
 * LADSPA plugin, so PipeWire's filter-chain can run it (Settings > Microphone > Noise suppression > SpeexDSP).
 * SpeexDSP ships no LADSPA / LV2 plugin of its own; this is the thin integration layer.
 *
 * Built on request by scripts/micnoise/micnoise.sh (`build-speex`) into ~/.local/lib/ladspa, or by Nix
 * (nix/speex-ladspa.nix). Needs only libspeexdsp: the LADSPA ABI below is declared here, so no ladspa.h.
 *
 *   cc -O2 -fPIC -shared -o libmonolith_speex_ladspa.so speex_ladspa.c -lspeexdsp
 *
 * The preprocessor works on fixed 10 ms frames; the host's blocks are any size, so the input is gathered in a
 * frame buffer and the output comes one frame later (10 ms latency). Controls are applied on frame boundaries.
 *
 * SPDX-License-Identifier: MIT (this file); SpeexDSP is BSD-3-Clause.
 */
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <speex/speex_preprocess.h>

/* ── the LADSPA 1.1 ABI (the parts this plugin uses) ── */
typedef float LADSPA_Data;
typedef void *LADSPA_Handle;
typedef int LADSPA_Properties;
typedef int LADSPA_PortDescriptor;
typedef int LADSPA_PortRangeHintDescriptor;
typedef struct { LADSPA_PortRangeHintDescriptor HintDescriptor; LADSPA_Data LowerBound, UpperBound; } LADSPA_PortRangeHint;
typedef struct _LADSPA_Descriptor {
    unsigned long UniqueID;
    const char *Label;
    LADSPA_Properties Properties;
    const char *Name, *Maker, *Copyright;
    unsigned long PortCount;
    const LADSPA_PortDescriptor *PortDescriptors;
    const char *const *PortNames;
    const LADSPA_PortRangeHint *PortRangeHints;
    void *ImplementationData;
    LADSPA_Handle (*instantiate)(const struct _LADSPA_Descriptor *, unsigned long);
    void (*connect_port)(LADSPA_Handle, unsigned long, LADSPA_Data *);
    void (*activate)(LADSPA_Handle);
    void (*run)(LADSPA_Handle, unsigned long);
    void (*run_adding)(LADSPA_Handle, unsigned long);
    void (*set_run_adding_gain)(LADSPA_Handle, LADSPA_Data);
    void (*deactivate)(LADSPA_Handle);
    void (*cleanup)(LADSPA_Handle);
} LADSPA_Descriptor;
#define LADSPA_PROPERTY_HARD_RT_CAPABLE 0x4
#define LADSPA_PORT_INPUT 0x1
#define LADSPA_PORT_OUTPUT 0x2
#define LADSPA_PORT_CONTROL 0x4
#define LADSPA_PORT_AUDIO 0x8
#define LADSPA_HINT_BOUNDED_BELOW 0x1
#define LADSPA_HINT_BOUNDED_ABOVE 0x2
#define LADSPA_HINT_TOGGLED 0x4
#define LADSPA_HINT_DEFAULT_MINIMUM 0x40
#define LADSPA_HINT_DEFAULT_MIDDLE 0x100
#define LADSPA_HINT_DEFAULT_0 0x200
#define LADSPA_HINT_DEFAULT_1 0x240
#define LADSPA_HINT_INTEGER 0x20

enum { P_IN, P_OUT, P_SUPPRESS, P_AGC, P_AGC_LEVEL, P_DEREVERB, P_COUNT };

typedef struct {
    SpeexPreprocessState *st;
    int frame, pos;
    spx_int16_t *buf;             /* the frame being gathered, processed in place */
    float *out;                   /* the last processed frame, played while the next one is gathered */
    LADSPA_Data *port[P_COUNT];
    float suppress, agc, level, dereverb;   /* values last applied */
} Speex;

static void apply(Speex *s, int force) {
    float sup = *s->port[P_SUPPRESS], agc = *s->port[P_AGC] > 0.5f, lvl = *s->port[P_AGC_LEVEL], der = *s->port[P_DEREVERB] > 0.5f;
    if (force || sup != s->suppress) {
        spx_int32_t v = (spx_int32_t)lrintf(sup < -90 ? -90 : sup > 0 ? 0 : sup);
        speex_preprocess_ctl(s->st, SPEEX_PREPROCESS_SET_NOISE_SUPPRESS, &v);
        s->suppress = sup;
    }
    if (force || agc != s->agc || lvl != s->level) {
        spx_int32_t on = agc;
        speex_preprocess_ctl(s->st, SPEEX_PREPROCESS_SET_AGC, &on);   /* fails quietly on fixed-point builds */
        float target = 32768.0f * powf(10.0f, (lvl < -40 ? -40 : lvl > -3 ? -3 : lvl) / 20.0f);
        speex_preprocess_ctl(s->st, SPEEX_PREPROCESS_SET_AGC_LEVEL, &target);
        s->agc = agc; s->level = lvl;
    }
    if (force || der != s->dereverb) {
        spx_int32_t on = der;
        speex_preprocess_ctl(s->st, SPEEX_PREPROCESS_SET_DEREVERB, &on);
        s->dereverb = der;
    }
}

static LADSPA_Handle instantiate(const LADSPA_Descriptor *d, unsigned long rate) {
    (void)d;
    Speex *s = calloc(1, sizeof *s);
    if (!s) return NULL;
    s->frame = (int)(rate / 100);                 /* 10 ms */
    if (s->frame < 80) s->frame = 80;
    s->buf = calloc((size_t)s->frame, sizeof *s->buf);
    s->out = calloc((size_t)s->frame, sizeof *s->out);
    s->st = speex_preprocess_state_init(s->frame, (int)rate);
    if (!s->buf || !s->out || !s->st) {
        if (s->st) speex_preprocess_state_destroy(s->st);
        free(s->buf); free(s->out); free(s);
        return NULL;
    }
    spx_int32_t on = 1;
    speex_preprocess_ctl(s->st, SPEEX_PREPROCESS_SET_DENOISE, &on);
    return s;
}

static void connect_port(LADSPA_Handle h, unsigned long p, LADSPA_Data *data) {
    if (p < P_COUNT) ((Speex *)h)->port[p] = data;
}

static void activate(LADSPA_Handle h) {
    Speex *s = h;
    s->pos = 0;
    memset(s->out, 0, (size_t)s->frame * sizeof *s->out);
    apply(s, 1);
}

static void run(LADSPA_Handle h, unsigned long n) {
    Speex *s = h;
    const LADSPA_Data *in = s->port[P_IN];
    LADSPA_Data *out = s->port[P_OUT];
    for (unsigned long i = 0; i < n; i++) {
        float x = in[i] * 32767.0f;
        float o = s->out[s->pos];
        s->buf[s->pos] = (spx_int16_t)(x > 32767.0f ? 32767 : x < -32768.0f ? -32768 : lrintf(x));
        out[i] = o;
        if (++s->pos == s->frame) {
            apply(s, 0);
            speex_preprocess_run(s->st, s->buf);
            for (int k = 0; k < s->frame; k++) s->out[k] = s->buf[k] / 32768.0f;
            s->pos = 0;
        }
    }
}

static void cleanup(LADSPA_Handle h) {
    Speex *s = h;
    speex_preprocess_state_destroy(s->st);
    free(s->buf); free(s->out); free(s);
}

static const LADSPA_PortDescriptor port_desc[P_COUNT] = {
    LADSPA_PORT_INPUT | LADSPA_PORT_AUDIO, LADSPA_PORT_OUTPUT | LADSPA_PORT_AUDIO,
    LADSPA_PORT_INPUT | LADSPA_PORT_CONTROL, LADSPA_PORT_INPUT | LADSPA_PORT_CONTROL,
    LADSPA_PORT_INPUT | LADSPA_PORT_CONTROL, LADSPA_PORT_INPUT | LADSPA_PORT_CONTROL,
};
static const char *const port_names[P_COUNT] = {
    "Input", "Output", "Noise suppression (dB)", "AGC", "AGC level (dBFS)", "Dereverb",
};
static const LADSPA_PortRangeHint port_hints[P_COUNT] = {
    { 0, 0, 0 }, { 0, 0, 0 },
    { LADSPA_HINT_BOUNDED_BELOW | LADSPA_HINT_BOUNDED_ABOVE | LADSPA_HINT_DEFAULT_MIDDLE, -60, 0 },
    { LADSPA_HINT_TOGGLED | LADSPA_HINT_DEFAULT_0, 0, 1 },
    { LADSPA_HINT_BOUNDED_BELOW | LADSPA_HINT_BOUNDED_ABOVE | LADSPA_HINT_DEFAULT_MIDDLE, -30, -6 },
    { LADSPA_HINT_TOGGLED | LADSPA_HINT_DEFAULT_0, 0, 1 },
};
static const LADSPA_Descriptor descriptor = {
    0x6d6f7370,    /* "mosp" */
    "monolith_speex_mono", LADSPA_PROPERTY_HARD_RT_CAPABLE,
    "MONOLITH SpeexDSP noise suppressor (mono)", "monolith-dotfiles", "MIT (plugin), BSD-3-Clause (SpeexDSP)",
    P_COUNT, port_desc, port_names, port_hints, NULL,
    instantiate, connect_port, activate, run, NULL, NULL, NULL, cleanup,
};

__attribute__((visibility("default"))) const LADSPA_Descriptor *ladspa_descriptor(unsigned long index) {
    return index == 0 ? &descriptor : NULL;
}
