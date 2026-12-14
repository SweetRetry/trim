#pragma once
#include <CoreAudio/CoreAudio.h>
#include <stdbool.h>
#include <stdint.h>

CF_ASSUME_NONNULL_BEGIN

enum { TrimBandCount = 10, TrimMaxSources = 16 };

extern const double TrimBandFrequencies[TrimBandCount];

typedef struct TrimMixer TrimMixer;

TrimMixer *TrimMixerCreate(double sampleRate, uint32_t sourceCount);
void TrimMixerDestroy(TrimMixer *mixer);

void TrimMixerSetSourceGain(TrimMixer *mixer, uint32_t source, float gain);
void TrimMixerSetBandGains(TrimMixer *mixer, const float decibels[_Nonnull TrimBandCount]);
void TrimMixerSetLimiterEnabled(TrimMixer *mixer, bool enabled);

float TrimMixerTakeSourcePeak(TrimMixer *mixer, uint32_t source);
float TrimMixerTakeOutputPeak(TrimMixer *mixer);
float TrimMixerGainReduction(TrimMixer *mixer);
uint64_t TrimMixerFramesRendered(TrimMixer *mixer);
uint64_t TrimMixerSourceHeardFrames(TrimMixer *mixer, uint32_t source);

void TrimMixerProcess(TrimMixer *mixer, float *left, float *right, uint32_t frames);
OSStatus TrimMixerRender(AudioObjectID device, const AudioTimeStamp *now, const AudioBufferList *input, const AudioTimeStamp *inputTime,
                         AudioBufferList *output, const AudioTimeStamp *outputTime, void *_Nullable mixer);

CF_ASSUME_NONNULL_END
