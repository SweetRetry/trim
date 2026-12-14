#include "AudioDSP.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static const double rate = 48000;
static int failures = 0;

static void expect(const char *what, double got, double want, double tolerance) {
    int ok = fabs(got - want) <= tolerance;
    printf("%s %s: got %.3f, want %.3f\n", ok ? "ok  " : "FAIL", what, got, want);
    failures += !ok;
}

static double level(TrimMixer *mixer, double frequency, double amplitude, double seconds, double measureFrom) {
    static double phase = 0;
    double sum = 0;
    uint32_t counted = 0, total = (uint32_t)(seconds * rate);
    for (uint32_t done = 0; done < total; done += 512) {
        float left[512], right[512];
        for (int i = 0; i < 512; i++) { left[i] = right[i] = (float)(amplitude * sin(phase)); phase += 2 * M_PI * frequency / rate; }
        TrimMixerProcess(mixer, left, right, 512);
        if (done >= measureFrom * rate) for (int i = 0; i < 512; i++) { sum += (double)left[i] * left[i]; counted++; }
    }
    return 20 * log10(sqrt(sum / counted) * sqrt(2));
}

int main(void) {
    TrimMixer *flat = TrimMixerCreate(rate, 1);
    float in[512], l[512], r[512];
    double worst = 0;
    for (int i = 0; i < 512; i++) in[i] = l[i] = r[i] = (float)sin(i * 0.37) * 0.5f;
    TrimMixerProcess(flat, l, r, 512);
    for (int i = 0; i < 512; i++) worst = fmax(worst, fabs(l[i] - in[i]));
    expect("flat curve passes audio through untouched, worst sample error", worst, 0, 0);

    TrimMixer *eq = TrimMixerCreate(rate, 1);
    float mid[TrimBandCount] = {0, 0, 0, 0, 0, 6, 0, 0, 0, 0};
    TrimMixerSetBandGains(eq, mid);
    expect("+6 dB band at 1 kHz lifts 1 kHz, dB", level(eq, 1000, 0.1, 2, 1) + 20, 6.0, 0.1);
    expect("+6 dB band at 1 kHz leaves 125 Hz, dB", level(eq, 125, 0.1, 2, 1) + 20, 0.05, 0.1);
    expect("+6 dB band at 1 kHz leaves 8 kHz, dB", level(eq, 8000, 0.1, 2, 1) + 20, 0.04, 0.1);

    TrimMixer *guard = TrimMixerCreate(rate, 1);
    TrimMixerSetLimiterEnabled(guard, true);
    expect("limiter leaves steady -30 dBFS alone, dBFS", level(guard, 440, 0.0316, 6, 5), -30.0, 0.1);
    expect("limiter holds a jump to -3 dBFS for the first 0.3 s, dBFS", level(guard, 440, 0.708, 0.3, 0.05), -15.5, 0.5);
    expect("limiter lets the new level through after 12 s, dBFS", level(guard, 440, 0.708, 12, 11.5), -3.0, 0.1);

    TrimMixer *hot = TrimMixerCreate(rate, 1);
    TrimMixerSetLimiterEnabled(hot, true);
    float boost[TrimBandCount] = {0, 0, 0, 0, 12, 12, 12, 0, 0, 0};
    TrimMixerSetBandGains(hot, boost);
    level(hot, 1000, 0.9, 12, 11);
    expect("limiter ceiling caps a boosted full-scale tone, peak", TrimMixerTakeOutputPeak(hot), 0.89, 0.001);

    AudioBufferList *input = calloc(1, sizeof(AudioBufferList) + sizeof(AudioBuffer));
    AudioBufferList output = {0};
    AudioTimeStamp time = {0};
    float a[512], b[512], out[512];
    for (int i = 0; i < 512; i++) { a[i] = 0.2f; b[i] = 0.4f; }
    input->mNumberBuffers = 2;
    input->mBuffers[0] = (AudioBuffer){2, sizeof a, a};
    input->mBuffers[1] = (AudioBuffer){2, sizeof b, b};
    output.mNumberBuffers = 1;
    output.mBuffers[0] = (AudioBuffer){2, sizeof out, out};
    TrimMixer *mix = TrimMixerCreate(rate, 2);
    TrimMixerSetSourceGain(mix, 0, 0.5f);
    TrimMixerSetSourceGain(mix, 1, 0.25f);
    TrimMixerRender(0, &time, input, &time, &output, &time, mix);
    expect("render mixes 0.2 at 50% with 0.4 at 25%", out[100], 0.2, 0.0001);
    expect("render reports the second source's input peak", TrimMixerTakeSourcePeak(mix, 1), 0.4, 0.0001);
    expect("render counts frames", (double)TrimMixerFramesRendered(mix), 256, 0);
    return failures != 0;
}
