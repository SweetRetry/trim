#include "AudioDSP.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

const double TrimBandFrequencies[TrimBandCount] = {31.25, 62.5, 125, 250, 500, 1000, 2000, 4000, 8000, 16000};

enum { ChunkFrames = 1024, CoefficientCount = 5 };

static const double BandQ = 1.41;
static const double CoefficientGlide = 0.25;
static const double Ceiling = 0.89;
static const double SurgeAllowance = 2.82;
static const double RestingReference = 0.126;
static const double SurgeFloor = 0.0316;
static const double SilenceGate = 0.003;
static const float HeardFloor = 0.001f;

typedef struct { double c[CoefficientCount]; } Section;
typedef struct { Section bands[TrimBandCount]; } Curve;

struct TrimMixer {
    double sampleRate;
    uint32_t sourceCount;

    _Atomic(float) sourceGain[TrimMaxSources];
    _Atomic(float) sourcePeak[TrimMaxSources];
    _Atomic(float) outputPeak;
    _Atomic(float) gainReduction;
    _Atomic(uint64_t) frames;
    _Atomic(uint64_t) sourceHeard[TrimMaxSources];
    atomic_bool limiterEnabled;

    atomic_flag curveBusy;
    atomic_bool curvePending;
    Curve pendingCurve;

    Curve target, current;
    double state[2][TrimBandCount][2];

    double fast, reference, gain;
    double attack, release, referenceRise, referenceRest, gainAttack, gainRelease;
};

static double pole(double seconds, double sampleRate) {
    return exp(-1.0 / (seconds * sampleRate));
}

static Section peaking(double frequency, double decibels, double sampleRate) {
    Section identity = {{1, 0, 0, 0, 0}};
    if (decibels == 0 || frequency >= sampleRate * 0.45) return identity;
    double a = pow(10, decibels / 40), w = 2 * M_PI * frequency / sampleRate, alpha = sin(w) / (2 * BandQ), a0 = 1 + alpha / a;
    Section section = {{(1 + alpha * a) / a0, -2 * cos(w) / a0, (1 - alpha * a) / a0, -2 * cos(w) / a0, (1 - alpha / a) / a0}};
    return section;
}

TrimMixer *TrimMixerCreate(double sampleRate, uint32_t sourceCount) {
    TrimMixer *mixer = calloc(1, sizeof(TrimMixer));
    mixer->sampleRate = sampleRate;
    mixer->sourceCount = sourceCount < TrimMaxSources ? sourceCount : TrimMaxSources;
    for (int i = 0; i < TrimMaxSources; i++) atomic_store(&mixer->sourceGain[i], 1);
    for (int band = 0; band < TrimBandCount; band++) mixer->target.bands[band] = mixer->current.bands[band] = peaking(0, 0, sampleRate);
    atomic_flag_clear(&mixer->curveBusy);
    mixer->reference = RestingReference;
    mixer->gain = 1;
    mixer->attack = pole(0.001, sampleRate);
    mixer->release = pole(0.12, sampleRate);
    mixer->referenceRise = pole(3.0, sampleRate);
    mixer->referenceRest = pole(20.0, sampleRate);
    mixer->gainAttack = pole(0.002, sampleRate);
    mixer->gainRelease = pole(0.25, sampleRate);
    return mixer;
}

void TrimMixerDestroy(TrimMixer *mixer) { free(mixer); }

void TrimMixerSetSourceGain(TrimMixer *mixer, uint32_t source, float gain) {
    if (source < TrimMaxSources) atomic_store(&mixer->sourceGain[source], gain);
}

void TrimMixerSetBandGains(TrimMixer *mixer, const float decibels[TrimBandCount]) {
    Curve curve;
    for (int band = 0; band < TrimBandCount; band++) curve.bands[band] = peaking(TrimBandFrequencies[band], decibels[band], mixer->sampleRate);
    while (atomic_flag_test_and_set(&mixer->curveBusy)) {}
    mixer->pendingCurve = curve;
    atomic_store(&mixer->curvePending, true);
    atomic_flag_clear(&mixer->curveBusy);
}

void TrimMixerSetLimiterEnabled(TrimMixer *mixer, bool enabled) { atomic_store(&mixer->limiterEnabled, enabled); }
float TrimMixerTakeSourcePeak(TrimMixer *mixer, uint32_t source) { return source < TrimMaxSources ? atomic_exchange(&mixer->sourcePeak[source], 0) : 0; }
float TrimMixerTakeOutputPeak(TrimMixer *mixer) { return atomic_exchange(&mixer->outputPeak, 0); }
float TrimMixerGainReduction(TrimMixer *mixer) { return atomic_load(&mixer->gainReduction); }
uint64_t TrimMixerFramesRendered(TrimMixer *mixer) { return atomic_load(&mixer->frames); }
uint64_t TrimMixerSourceHeardFrames(TrimMixer *mixer, uint32_t source) { return source < TrimMaxSources ? atomic_load(&mixer->sourceHeard[source]) : 0; }

static void adoptPendingCurve(TrimMixer *mixer) {
    if (!atomic_load(&mixer->curvePending) || atomic_flag_test_and_set(&mixer->curveBusy)) return;
    mixer->target = mixer->pendingCurve;
    atomic_store(&mixer->curvePending, false);
    atomic_flag_clear(&mixer->curveBusy);
}

static void equalize(TrimMixer *mixer, float *channel, int index, uint32_t frames) {
    for (int band = 0; band < TrimBandCount; band++) {
        const double *c = mixer->current.bands[band].c;
        if (c[0] == 1 && c[1] == 0 && c[2] == 0 && c[3] == 0 && c[4] == 0) continue;
        double z1 = mixer->state[index][band][0], z2 = mixer->state[index][band][1];
        for (uint32_t i = 0; i < frames; i++) {
            double x = channel[i], y = c[0] * x + z1;
            z1 = c[1] * x - c[3] * y + z2;
            z2 = c[2] * x - c[4] * y;
            channel[i] = (float)y;
        }
        mixer->state[index][band][0] = z1;
        mixer->state[index][band][1] = z2;
    }
}

static void restrain(TrimMixer *mixer, float *left, float *right, uint32_t frames) {
    double fast = mixer->fast, reference = mixer->reference, gain = mixer->gain;
    for (uint32_t i = 0; i < frames; i++) {
        double level = fmax(fabs(left[i]), fabs(right[i]));
        fast = level > fast ? level + (fast - level) * mixer->attack : level + (fast - level) * mixer->release;
        if (fast > SilenceGate) reference += (fast - reference) * (1 - mixer->referenceRise);
        else reference += (RestingReference - reference) * (1 - mixer->referenceRest);

        double allowed = fmin(fmax(reference * SurgeAllowance, SurgeFloor), Ceiling);
        double wanted = fast > allowed ? allowed / fast : 1;
        gain = wanted < gain ? wanted + (gain - wanted) * mixer->gainAttack : wanted + (gain - wanted) * mixer->gainRelease;
        left[i] = (float)fmax(fmin(left[i] * gain, Ceiling), -Ceiling);
        right[i] = (float)fmax(fmin(right[i] * gain, Ceiling), -Ceiling);
    }
    mixer->fast = fast;
    mixer->reference = reference;
    mixer->gain = gain;
    atomic_store(&mixer->gainReduction, (float)(20 * log10(fmax(gain, 1e-6))));
}

void TrimMixerProcess(TrimMixer *mixer, float *left, float *right, uint32_t frames) {
    adoptPendingCurve(mixer);
    for (int band = 0; band < TrimBandCount; band++) {
        for (int k = 0; k < CoefficientCount; k++) {
            double *value = &mixer->current.bands[band].c[k], goal = mixer->target.bands[band].c[k];
            *value = fabs(goal - *value) < 1e-9 ? goal : *value + (goal - *value) * CoefficientGlide;
        }
    }
    equalize(mixer, left, 0, frames);
    equalize(mixer, right, 1, frames);
    if (atomic_load(&mixer->limiterEnabled)) restrain(mixer, left, right, frames);

    float peak = atomic_load(&mixer->outputPeak);
    for (uint32_t i = 0; i < frames; i++) peak = fmaxf(peak, fmaxf(fabsf(left[i]), fabsf(right[i])));
    atomic_store(&mixer->outputPeak, peak);
    atomic_fetch_add(&mixer->frames, frames);
}

static void mixSources(TrimMixer *mixer, const AudioBufferList *input, uint32_t offset, uint32_t frames, float *left, float *right) {
    memset(left, 0, frames * sizeof(float));
    memset(right, 0, frames * sizeof(float));
    uint32_t first = input->mNumberBuffers > mixer->sourceCount ? input->mNumberBuffers - mixer->sourceCount : 0;
    for (uint32_t buffer = first; buffer < input->mNumberBuffers; buffer++) {
        uint32_t source = buffer - first, channels = input->mBuffers[buffer].mNumberChannels;
        const float *samples = input->mBuffers[buffer].mData;
        if (!samples || channels == 0) continue;
        samples += (size_t)offset * channels;
        float gain = atomic_load(&mixer->sourceGain[source]), peak = atomic_load(&mixer->sourcePeak[source]);
        uint32_t heard = 0;
        for (uint32_t i = 0; i < frames; i++) {
            float l = samples[i * channels], r = samples[i * channels + (channels > 1 ? 1 : 0)], level = fmaxf(fabsf(l), fabsf(r));
            heard += level > HeardFloor;
            peak = fmaxf(peak, level);
            left[i] += l * gain;
            right[i] += r * gain;
        }
        atomic_store(&mixer->sourcePeak[source], peak);
        atomic_fetch_add(&mixer->sourceHeard[source], heard);
    }
}

static void writeOutput(AudioBufferList *output, uint32_t offset, uint32_t frames, const float *left, const float *right) {
    uint32_t channel = 0;
    for (uint32_t buffer = 0; buffer < output->mNumberBuffers; buffer++) {
        uint32_t channels = output->mBuffers[buffer].mNumberChannels;
        float *samples = output->mBuffers[buffer].mData;
        if (!samples) { channel += channels; continue; }
        samples += (size_t)offset * channels;
        for (uint32_t c = 0; c < channels; c++, channel++) {
            const float *from = channel == 0 ? left : channel == 1 ? right : NULL;
            for (uint32_t i = 0; i < frames; i++) samples[i * channels + c] = from ? from[i] : 0;
        }
    }
}

OSStatus TrimMixerRender(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *input, const AudioTimeStamp *inputTime,
                         AudioBufferList *output, const AudioTimeStamp *outputTime, void *context) {
    TrimMixer *mixer = context;
    if (!mixer || output->mNumberBuffers == 0 || output->mBuffers[0].mNumberChannels == 0) return noErr;
    uint32_t total = output->mBuffers[0].mDataByteSize / (output->mBuffers[0].mNumberChannels * sizeof(float));
    float left[ChunkFrames], right[ChunkFrames];
    for (uint32_t offset = 0; offset < total; offset += ChunkFrames) {
        uint32_t frames = total - offset < ChunkFrames ? total - offset : ChunkFrames;
        mixSources(mixer, input, offset, frames, left, right);
        TrimMixerProcess(mixer, left, right, frames);
        writeOutput(output, offset, frames, left, right);
    }
    return noErr;
}
