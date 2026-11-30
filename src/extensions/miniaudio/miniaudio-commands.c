//   ____  __   __        ______        __
//  / __ \/ /__/ /__ ___ /_  __/__ ____/ /
// / /_/ / / _  / -_|_-<_ / / / -_) __/ _ \
// \____/_/\_,_/\__/___(@)_/  \__/\__/_// /
//  ~~~ oldes.huhuman at gmail.com ~~~ /_/
//
// SPDX-License-Identifier: MIT
// =============================================================================
// Rebol/MiniAudio extension commands
// =============================================================================


#include "gen-miniaudio.h"
#include "miniaudio-extension.h"
#include <stdio.h>
#include <stdlib.h> // malloc
#include <math.h>   // fmin, fmax

// COMMAND, FRM_IS_HANDLE, ARG_Double/Float/Int32, ARG_Handle_Series,
// RETURN_ERROR, RETURN_HANDLE, APPEND_STRING and the trace macros are all
// provided by the shared reb-ext-common.h part of the extension API header.

#define ARG_Is_MAEngine(n)    FRM_IS_HANDLE(n, Handle_MAEngine)
#define ARG_Is_MASound(n)     FRM_IS_HANDLE(n, Handle_MASound)
#define ARG_Is_MANoise(n)     FRM_IS_HANDLE(n, Handle_MANoise)
#define ARG_Is_MAWaveform(n)  FRM_IS_HANDLE(n, Handle_MAWaveform)
#define ARG_Is_MAGroup(n)     FRM_IS_HANDLE(n, Handle_MAGroup)
#define ARG_Is_MAStream(n)    FRM_IS_HANDLE(n, Handle_MAStream)
#define ARG_MASound(n)        (ARG_Is_MASound(n)    ? (ma_sound*)(RXA_HANDLE_CONTEXT(frm, n)->handle) : NULL)
#define ARG_MAGroup(n)        (ARG_Is_MAGroup(n)    ? (ma_sound_group*)(RXA_HANDLE_CONTEXT(frm, n)->handle) : NULL)
#define ARG_MANoise(n)        (ARG_Is_MANoise(n)    ? (ma_noise*)(RXA_HANDLE_CONTEXT(frm, n)->handle) : NULL)
#define ARG_MAWaveform(n)     (ARG_Is_MAWaveform(n) ? (ma_waveform*)(RXA_HANDLE_CONTEXT(frm, n)->handle) : NULL)
#define ARG_Is_DataSource(n)  (RXA_TYPE(frm,n) == RXT_HANDLE && (RXA_HANDLE_TYPE(frm, n) == Handle_MANoise || RXA_HANDLE_TYPE(frm, n) == Handle_MAWaveform || RXA_HANDLE_TYPE(frm, n) == Handle_MABuffer || RXA_HANDLE_TYPE(frm, n) == Handle_MAStream) )
#define ARG_DataSource(n)     (ma_data_source*)(RXA_HANDLE_CONTEXT(frm, n)->handle)

#define ASSERT_CONTEXT()   if(!gContextReady) RETURN_ERROR("MiniAudio context is not initialized!");
#define ASSERT_ENGINE()    if(pEngine == NULL) RETURN_ERROR("No playback device initialized!");


MAContext* pEngine = NULL;
REBHOB*    pEngineHob = NULL;
ma_context gContext;
ma_resource_manager gResourceManager;
int gContextReady = 0;


//== library startup ==========================================================

// Called once from the extension's entry point (both build modes), because
// the generated `init-words` command does nothing but map the word lists.
int MiniAudio_Startup(void) {
	ma_resource_manager_config config;

	if (gContextReady) return 1;

	config = ma_resource_manager_config_init();
	/* ma_format_f32 should almost always be used as that's what the engine
	   (and most everything else) uses for mixing. */
	config.decodedFormat     = ma_format_f32;
	/* Setting the channel count to 0 will cause sounds to use their native
	   channel count. */
	config.decodedChannels   = 0;
	/* A consistent sample rate avoids expensive resampling in the audio
	   thread - it is done by the loading thread(s) instead. */
	config.decodedSampleRate = 44100;

	if (MA_SUCCESS != ma_resource_manager_init(&config, &gResourceManager)) {
		trace("Failed to initialize the MiniAudio resource manager!");
		return 0;
	}
	if (MA_SUCCESS != ma_context_init(NULL, 0, NULL, &gContext)) {
		trace("Failed to initialize the MiniAudio context!");
		ma_resource_manager_uninit(&gResourceManager);
		return 0;
	}
	gContextReady = 1;
	return 1;
}


static ma_uint64 abs_sound_frames(RXIARG *arg, ma_sound *sound) {
	ma_engine *engine = ma_sound_get_engine(sound);
	return arg->uint64 + ma_engine_get_time_in_pcm_frames(engine);
}
static ma_uint64 abs_sound_time_to_frames(RXIARG *arg, ma_sound *sound) {
	ma_engine *engine = ma_sound_get_engine(sound);
	ma_uint64 frames = (arg->uint64 * ma_engine_get_sample_rate(engine)) / 1000000000;
	return frames + ma_engine_get_time_in_pcm_frames(engine);
}

static ma_result sound_init_from_arg(RXIARG *file, REBSER **out_ser, ma_uint32 flags, ma_sound_group* pGroup, ma_fence* pDoneFence, ma_sound* pSound) {
	REBSER *ser;
#ifdef TO_WINDOWS
	// Convert Rebol file to a full local path (wide chars)
	ser = RL_TO_LOCAL_PATH(file, 1, 0);
	if (!ser) return MA_INVALID_FILE;
	*out_ser = RL_TO_REBOL_PATH(SERIES_DATA(ser), SERIES_TAIL(ser), 1); // back to UTF-8
	return ma_sound_init_from_file_w(pEngine->engine, (const wchar_t*)SERIES_DATA(ser), 0, pGroup, NULL, pSound);
#endif
	// Posix version... the local path is requested as UTF-8 directly.
	ser = RL_TO_LOCAL_PATH(file, 1, 1);
	if (!ser) return MA_INVALID_FILE;
	*out_ser = ser;
	return ma_sound_init_from_file(pEngine->engine, (const char*)SERIES_DATA(ser), 0, pGroup, NULL, pSound);
}


// Builds the resource manager name under which a binary is registered.
// Derived from the series pointer and index, so loading the same binary
// twice resolves to the same name and the manager just bumps its refcount.
static void memory_source_name(RXIARG *bin, char *out, size_t size) {
	snprintf(out, size, "mem://%p+%u",
		(void*)bin->series, (unsigned int)bin->index);
}

// Initializes a sound from encoded audio held in a Rebol binary.
//
// Neither the resource manager nor the decoder copies the data, so the
// series must outlive the sound: the caller keeps the binary in the sound
// handle's block (GC) and the series is locked here so that append, insert
// and clear raise an error instead of reallocating under the audio thread.
// The lock is never removed - `copy` gives back a mutable binary.
static ma_result sound_init_from_binary(RXIARG *bin, ma_uint32 flags, ma_sound_group* pGroup, ma_sound* pSound) {
	char name[64];
	REBSER *ser = (REBSER*)bin->series;
	REBCNT  len;
	ma_result result;

	if (!ser) return MA_INVALID_ARGS;
	len = SERIES_TAIL(ser);
	if (bin->index >= len) return MA_INVALID_ARGS; // nothing to decode
	len -= bin->index;

	memory_source_name(bin, name, sizeof(name));
	result = ma_resource_manager_register_encoded_data(
		&gResourceManager, name, SERIES_DATA(ser) + bin->index, (size_t)len);
	if (result != MA_SUCCESS) return result;

	LOCK_SERIES(ser);

	result = ma_sound_init_from_file(pEngine->engine, name, flags, pGroup, NULL, pSound);
	if (result != MA_SUCCESS) {
		ma_resource_manager_unregister_data(&gResourceManager, name);
	}
	return result;
}


static void onSoundEnd(void* hob, ma_sound* pSound) {
	trace("sound end ");
}

static void data_callback(ma_device* pDevice, void* pOutput, const void* pInput, ma_uint32 frameCount)
{
	RXIARG args[4];
	MAContext* ctx;

	(void)pInput;

	ctx = (MAContext*)pDevice->pUserData;
	if (ctx == NULL || ctx->engine == NULL) return;

	if (ctx->callback.obj) {
		CLEAR(&args[0], sizeof(args));
		ctx->callback.args = args;

		// Pass a requested frame count and total engine frames count
		RXI_COUNT(args) = 2;
		RXI_TYPE(args, 1) = RXT_INTEGER;
		args[1].uint64 = frameCount;

		RXI_TYPE(args, 2) = RXT_INTEGER;
		args[2].uint64 = ma_engine_get_time_in_pcm_frames(ctx->engine);

		RL_CALLBACK(&ctx->callback);
	}

	ma_engine_read_pcm_frames(ctx->engine, pOutput, frameCount, NULL);
}


int Common_mold(REBHOB *hob, REBSER *str) {
	int len;
	if (!str) return 0;
	SERIES_TAIL(str) = 0;
	APPEND_STRING(str, "0#%lx", (unsigned long)(uintptr_t)HOB_DATA(hob));
	return len;
}


int MAEngine_free(void* hndl) {
	RXIARG  arg;
	REBSER *blk;
	REBHOB *hob;
	MAContext *context;

	if (!hndl) return 0;
	hob = (REBHOB *)hndl;
	context = (MAContext*)HOB_DATA(hob);
	if (!context || !context->engine || !context->device) return 0;
	ma_device_stop(context->device);

	debug_print("release engine: %p is referenced: %i\n", HOB_DATA(hob), IS_MARK_HOB(hob) != 0);
	UNMARK_HOB(hob);
	blk = hob->series;
	if (blk) {
		int i = blk->tail;
		while (i-->0) {
			if (RXT_HANDLE == RL_GET_VALUE(blk, i, &arg)) {
				RL_FREE_HANDLE_CONTEXT(arg.handle.ptr);
			}
		}
		RESET_SERIES(blk);
		hob->series = NULL;
	}
	
	ma_device_uninit(context->device);
	ma_engine_uninit(context->engine);
	free(context->engine);
	free(context->device);
	context->engine = NULL;
	context->device = NULL;
	return 0;
}

//== ma-listener =============================================================//
// A listener belongs to an engine and has no lifetime of its own, so the
// handle only refers to it - releasing a listener handle frees nothing.

int MAListener_free(void* hndl) {
	return 0;
}

// Resolves the engine behind a listener handle, or NULL if the engine has
// already been released.
static ma_engine* listener_engine(REBHOB *hob) {
	MAListener *listener = (MAListener*)HOB_DATA(hob);
	MAContext  *context;
	if (!listener->engine || !IS_USED_HOB(listener->engine)) return NULL;
	context = (MAContext*)HOB_DATA(listener->engine);
	return context ? context->engine : NULL;
}

// Makes a handle for one listener of the given engine handle.
REBHOB* MAListener_make(REBHOB *engine_hob, ma_uint32 index) {
	REBHOB *hob = RL_MAKE_HANDLE_CONTEXT(Handle_MAListener);
	MAListener *listener;
	if (!hob) return NULL;
	listener = (MAListener*)HOB_DATA(hob);
	listener->engine = engine_hob;
	listener->index  = index;
	return hob;
}

int MAListener_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	MAListener *listener = (MAListener*)HOB_DATA(hob);
	ma_engine  *engine = listener_engine(hob);
	ma_vec3f    pos;
	if (!engine) return PE_BAD_SELECT; // the engine is gone
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_INDEX:
		*type = RXT_INTEGER;
		arg->int64 = listener->index;
		break;
	case W_MINIAUDIO_ARG_ENABLED:
		*type = RXT_LOGIC;
		arg->int32a = ma_engine_listener_is_enabled(engine, listener->index);
		break;
	case W_MINIAUDIO_ARG_POSITION:
		*type = RXT_PAIR;
		pos = ma_engine_listener_get_position(engine, listener->index);
		arg->dec32a = pos.x;
		arg->dec32b = pos.y;
		break;
	case W_MINIAUDIO_ARG_X:
	case W_MINIAUDIO_ARG_Y:
	case W_MINIAUDIO_ARG_Z:
		*type = RXT_DECIMAL;
		pos = ma_engine_listener_get_position(engine, listener->index);
		arg->dec64 =
			word == W_MINIAUDIO_ARG_X ? pos.x :
			word == W_MINIAUDIO_ARG_Y ? pos.y : pos.z;
		break;
	default:
		return PE_BAD_SELECT;
	}
	return PE_USE;
}

int MAListener_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	MAListener *listener = (MAListener*)HOB_DATA(hob);
	ma_engine  *engine = listener_engine(hob);
	ma_vec3f    pos;
	if (!engine) return PE_BAD_SET;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_ENABLED:
		if (*type != RXT_LOGIC) return PE_BAD_SET_TYPE;
		ma_engine_listener_set_enabled(engine, listener->index, arg->int32a);
		break;
	case W_MINIAUDIO_ARG_POSITION:
		if (*type != RXT_PAIR) return PE_BAD_SET_TYPE;
		// a pair carries only two components - keep the current z
		pos = ma_engine_listener_get_position(engine, listener->index);
		ma_engine_listener_set_position(engine, listener->index, arg->dec32a, arg->dec32b, pos.z);
		break;
	case W_MINIAUDIO_ARG_X:
	case W_MINIAUDIO_ARG_Y:
	case W_MINIAUDIO_ARG_Z:
		if (*type == RXT_INTEGER) arg->dec64 = (double)arg->int64;
		else if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		// miniaudio only sets the whole vector, so read-modify-write
		pos = ma_engine_listener_get_position(engine, listener->index);
		switch (word) {
		case W_MINIAUDIO_ARG_X: pos.x = (float)arg->dec64; break;
		case W_MINIAUDIO_ARG_Y: pos.y = (float)arg->dec64; break;
		case W_MINIAUDIO_ARG_Z: pos.z = (float)arg->dec64; break;
		}
		ma_engine_listener_set_position(engine, listener->index, pos.x, pos.y, pos.z);
		break;
	default:
		return PE_BAD_SET;
	}
	return PE_OK;
}



//== ma-stream ===============================================================//
// A ring buffer of PCM samples, written from Rebol while the audio thread
// reads it. ma_pcm_rb is lock free for exactly this one-producer /
// one-consumer case, so no Rebol code ever runs in the audio callback.
//
// The buffer owns its memory, so there is no series to keep or lock - the
// samples are copied in by `write`.

int MAStream_free(void* hndl) {
	if (hndl != NULL) {
		debug_print("release stream: %p\n", hndl);
		ma_pcm_rb_uninit((ma_pcm_rb*)hndl);
	}
	return 0;
}

int MAStream_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_pcm_rb *rb = (ma_pcm_rb*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_FORMAT:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_UNKNOWN + ma_pcm_rb_get_format(rb)];
		break;
	case W_MINIAUDIO_ARG_CHANNELS:
		*type = RXT_INTEGER;
		arg->uint64 = ma_pcm_rb_get_channels(rb);
		break;
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		*type = RXT_INTEGER;
		arg->uint64 = ma_pcm_rb_get_sample_rate(rb);
		break;
	case W_MINIAUDIO_ARG_FRAMES:
		// one subbuffer, so its size is the whole capacity
		*type = RXT_INTEGER;
		arg->uint64 = ma_pcm_rb_get_subbuffer_size(rb);
		break;
	case W_MINIAUDIO_ARG_DURATION:
		*type = RXT_TIME;
		arg->uint64 = ((ma_uint64)ma_pcm_rb_get_subbuffer_size(rb) * 1000000000)
		            / ma_pcm_rb_get_sample_rate(rb);
		break;
	case W_MINIAUDIO_ARG_PENDING:
		*type = RXT_INTEGER;
		arg->uint64 = ma_pcm_rb_available_read(rb);
		break;
	case W_MINIAUDIO_ARG_AVAILABLE:
		*type = RXT_INTEGER;
		arg->uint64 = ma_pcm_rb_available_write(rb);
		break;
	default:
		return PE_BAD_SELECT;
	}
	return PE_USE;
}

int MAStream_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_pcm_rb *rb = (ma_pcm_rb*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		// changes the playback speed of what is already queued
		if (*type != RXT_INTEGER) return PE_BAD_SET_TYPE;
		if (arg->int64 <= 0) return PE_BAD_SET;
		ma_pcm_rb_set_sample_rate(rb, (ma_uint32)arg->int64);
		break;
	default:
		return PE_BAD_SET;
	}
	return PE_OK;
}

//== ma-buffer ===============================================================//
// A buffer of raw PCM samples held in a Rebol vector or binary. miniaudio
// reads the samples in place, so the series must outlive the handle: it is
// kept in the handle's block (GC) and locked, like the encoded data of a
// sound loaded from a binary.

// Maps a Rebol vector element type onto a miniaudio sample format.
// Returns ma_format_unknown for a vector this extension cannot play -
// int8!, int64!, uint16!, uint32!, uint64! and float64! have no counterpart,
// and so does s24, which no Rebol vector type can hold.
static ma_format vector_sample_format(REBCNT info) {
	switch (RXI_VECTOR_TYPE(info)) {
	case VTUI08: return ma_format_u8;
	case VTSI16: return ma_format_s16;
	case VTSI32: return ma_format_s32;
	case VTSF32: return ma_format_f32;
	}
	return ma_format_unknown;
}

int MABuffer_free(void* hndl) {
	REBHOB *hob = (REBHOB*)hndl;
	ma_audio_buffer_uninit((ma_audio_buffer*)HOB_DATA(hob));
	if (hob->series) {
		RESET_SERIES(hob->series);
		hob->series = NULL;
	}
	return 0;
}

int MABuffer_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_audio_buffer *buffer = (ma_audio_buffer*)HOB_DATA(hob);
	ma_uint64 cursor;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_DATA:
		if (hob->series) {
			*type = RL_GET_VALUE(hob->series, 0, arg);
		}
		else *type = RXT_NONE;
		break;
	case W_MINIAUDIO_ARG_FORMAT:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_UNKNOWN + buffer->ref.format];
		break;
	case W_MINIAUDIO_ARG_CHANNELS:
		*type = RXT_INTEGER;
		arg->uint64 = buffer->ref.channels;
		break;
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		*type = RXT_INTEGER;
		arg->uint64 = buffer->ref.sampleRate;
		break;
	case W_MINIAUDIO_ARG_FRAMES:
		*type = RXT_INTEGER;
		arg->uint64 = buffer->ref.sizeInFrames;
		break;
	case W_MINIAUDIO_ARG_DURATION:
		*type = RXT_TIME;
		arg->uint64 = (buffer->ref.sizeInFrames * 1000000000) / buffer->ref.sampleRate;
		break;
	case W_MINIAUDIO_ARG_CURSOR:
		*type = RXT_INTEGER;
		ma_audio_buffer_get_cursor_in_pcm_frames(buffer, &cursor);
		arg->uint64 = cursor;
		break;
	default:
		return PE_BAD_SELECT;
	}
	return PE_USE;
}

int MABuffer_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_audio_buffer *buffer = (ma_audio_buffer*)HOB_DATA(hob);
	ma_uint64 frame;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);

	switch (word) {
	case W_MINIAUDIO_ARG_CURSOR:
		switch (*type) {
		case RXT_INTEGER: frame = (ma_uint64)arg->int64; break;
		case RXT_TIME:    frame = (arg->uint64 * buffer->ref.sampleRate) / 1000000000; break;
		default: return PE_BAD_SET_TYPE;
		}
		if (arg->int64 < 0 || frame > buffer->ref.sizeInFrames) return PE_BAD_SET;
		ma_audio_buffer_seek_to_pcm_frame(buffer, frame);
		break;
	default:
		return PE_BAD_SET;
	}
	return PE_OK;
}

int MAEngine_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	MAContext* context = (MAContext*)HOB_DATA(hob);
	ma_engine* engine = context->engine;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_RESOURCES:
		*type = RXT_BLOCK;
		arg->series = hob->series;
		arg->index = 0;
		break;
	case W_MINIAUDIO_ARG_VOLUME:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_engine_get_volume(engine);
		break;
	case W_MINIAUDIO_ARG_FRAMES:
		*type = RXT_INTEGER;
		arg->uint64 = ma_engine_get_time_in_pcm_frames(engine);
		break;
	case W_MINIAUDIO_ARG_TIME:
		*type = RXT_TIME;
		arg->int64 = ma_engine_get_time_in_milliseconds(engine) * 1000000;
		break;
	case W_MINIAUDIO_ARG_LISTENER: {
		REBHOB *lhob = MAListener_make(hob, 0);
		if (!lhob) return PE_BAD_SELECT;
		*type = RXT_HANDLE;
		arg->handle.hob   = lhob;
		arg->handle.type  = lhob->sym;
		arg->handle.flags = lhob->flags;
		break;
	}
	case W_MINIAUDIO_ARG_LISTENERS: {
		REBSER *blk;
		RXIARG  val;
		ma_uint32 i, count = ma_engine_get_listener_count(engine);
		blk = RL_MAKE_BLOCK(count);
		if (!blk) return PE_BAD_SELECT;
		for (i = 0; i < count; i++) {
			REBHOB *lhob = MAListener_make(hob, i);
			if (!lhob) return PE_BAD_SELECT;
			val.handle.hob   = lhob;
			val.handle.type  = lhob->sym;
			val.handle.flags = lhob->flags;
			RL_SET_VALUE(blk, i, val, RXT_HANDLE);
		}
		*type = RXT_BLOCK;
		arg->series = blk;
		arg->index  = 0;
		break;
	}
	case W_MINIAUDIO_ARG_CHANNELS:
		*type = RXT_INTEGER;
		arg->uint64 = ma_engine_get_channels(engine);
		break;
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		*type = RXT_INTEGER;
		arg->uint64 = ma_engine_get_sample_rate(engine);
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_engine_get_gain_db(engine);
		break;
	default:
		return PE_BAD_SELECT;	
	}
	return PE_USE;
}
int MAEngine_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	MAContext* context = (MAContext*)HOB_DATA(hob);
	ma_engine* engine = context->engine;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_VOLUME:
		switch (*type) {
		case RXT_DECIMAL:
		case RXT_PERCENT:
			ma_engine_set_volume(engine, (float)arg->dec64);
			break;
		case RXT_INTEGER:
			ma_engine_set_volume(engine, (float)arg->int64);
			break;
		default: 
			return PE_BAD_SET_TYPE;
		}
		break;
	case W_MINIAUDIO_ARG_FRAMES:
		if (*type != RXT_INTEGER) return PE_BAD_SET_TYPE;
		ma_engine_set_time_in_pcm_frames(engine, arg->uint64);
		break;
	case W_MINIAUDIO_ARG_TIME:
		if (*type != RXT_TIME) return PE_BAD_SET_TYPE;
		if (arg->uint64 < 0) return PE_BAD_SET;
		ma_engine_set_time_in_milliseconds(engine, arg->uint64 / 1000000);
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		if      (*type == RXT_DECIMAL) ma_engine_set_gain_db(engine, (float)arg->dec64);
		else if (*type == RXT_INTEGER) ma_engine_set_gain_db(engine, (float)arg->int64);
		else return PE_BAD_SET_TYPE;
		break;
	default:
		return PE_BAD_SET;	
	}
	return PE_OK;
}


int MASound_free(void* hndl) {
	REBHOB *hob;
	if (!hndl) return 0;
	hob = (REBHOB *)hndl;
	debug_print("release sound: %p is referenced: %i\n", HOB_DATA(hob), IS_MARK_HOB(hob) != 0);

	ma_sound *sound = (ma_sound*)HOB_DATA(hob);

	// Don't release it, if not referenced but still playing...
	if(!IS_MARK_HOB(hob) && ma_sound_is_playing(sound)) {
		debug_print("preventing sound release?\n");
		MARK_HOB(hob);
		return 0;
	}

	UNMARK_HOB(hob);
	ma_sound_uninit(sound);
	if (hob->series) {
		RXIARG arg;
		// A sound loaded from a binary keeps it as its source - drop the
		// resource manager's reference to it. The manager counts them, so
		// the data stays registered while other sounds still use it.
		if (RXT_BINARY == RL_GET_VALUE(hob->series, 0, &arg)) {
			char name[64];
			memory_source_name(&arg, name, sizeof(name));
			ma_resource_manager_unregister_data(&gResourceManager, name);
		}
		RESET_SERIES(hob->series);
		hob->series = NULL;
	}
	return 0;
}
int MASound_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_sound* sound = (ma_sound*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	ma_uint64 frames;
	ma_uint32 sampleRate;
	ma_vec3f pos;

	switch (word) {
	case W_MINIAUDIO_ARG_VOLUME:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_volume(sound);
		break;
	case W_MINIAUDIO_ARG_FADE_VOLUME:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_current_fade_volume(sound);
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_volume_linear_to_db(ma_sound_get_volume(sound));
		break;
	case W_MINIAUDIO_ARG_POSITION:
		*type = RXT_PAIR;
		pos = ma_sound_get_position(sound);
		arg->dec32a = pos.x;
		arg->dec32b = pos.y;
		break;
	case W_MINIAUDIO_ARG_PAN:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_pan(sound);
		break;
	case W_MINIAUDIO_ARG_PAN_MODE:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_BALANCE + ma_sound_get_pan_mode(sound)];
		break;
	case W_MINIAUDIO_ARG_PITCH:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_pitch(sound);
		break;
	case W_MINIAUDIO_ARG_CURSOR:
		*type = RXT_INTEGER;
		ma_sound_get_cursor_in_pcm_frames(sound, &frames);
		arg->int64 = frames;
		break;
	case W_MINIAUDIO_ARG_TIME:
		// NOTE: not ma_sound_get_time_in_pcm_frames - that one returns the
		// node's local time, which is only advanced while the graph is
		// processing the sound and is not affected by seeking.
		*type = RXT_TIME;
		ma_sound_get_cursor_in_pcm_frames(sound, &frames);
		sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
		arg->uint64 = (frames * 1000000000) / sampleRate;
		break;
	case W_MINIAUDIO_ARG_DURATION:
		*type = RXT_TIME;
		ma_sound_get_length_in_pcm_frames(sound, &frames);
		sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
		arg->uint64 = (frames * 1000000000) / sampleRate;
		break;
	case W_MINIAUDIO_ARG_FRAMES:
		*type = RXT_INTEGER;
		ma_sound_get_length_in_pcm_frames(sound, &frames);
		arg->int64 = frames;
		break;
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		*type = RXT_INTEGER;
		arg->int64 = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
		break;
	case W_MINIAUDIO_ARG_SPATIALIZE:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_is_spatialization_enabled(sound);
		break;
	case W_MINIAUDIO_ARG_IS_LOOPING:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_is_looping(sound);
		break;
	case W_MINIAUDIO_ARG_AT_END:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_at_end(sound);
		break;
	case W_MINIAUDIO_ARG_IS_PLAYING:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_is_playing(sound);
		break;
	case W_MINIAUDIO_ARG_SOURCE:
		if (hob->series) {
			*type = RL_GET_VALUE(hob->series, 0, arg);
		}
		else *type = RXT_NONE;
		break;

	case W_MINIAUDIO_ARG_START:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_state_time(sound, ma_node_state_started);
		break;	
	case W_MINIAUDIO_ARG_STOP:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_state_time(sound, ma_node_state_stopped);
		break;

	case W_MINIAUDIO_ARG_X:
		*type = RXT_DECIMAL;
		pos = ma_sound_get_position(sound);
		arg->dec64 = pos.x;
		break;
	case W_MINIAUDIO_ARG_Y:
		*type = RXT_DECIMAL;
		pos = ma_sound_get_position(sound);
		arg->dec64 = pos.y;
		break;
	case W_MINIAUDIO_ARG_Z:
		*type = RXT_DECIMAL;
		pos = ma_sound_get_position(sound);
		arg->dec64 = pos.z;
		break;

	//-- spatialization ------------------------------------------------
	case W_MINIAUDIO_ARG_ROLLOFF:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_rolloff(sound);
		break;
	case W_MINIAUDIO_ARG_MIN_DISTANCE:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_min_distance(sound);
		break;
	case W_MINIAUDIO_ARG_MAX_DISTANCE:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_max_distance(sound);
		break;
	case W_MINIAUDIO_ARG_MIN_GAIN:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_min_gain(sound);
		break;
	case W_MINIAUDIO_ARG_MAX_GAIN:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_max_gain(sound);
		break;
	case W_MINIAUDIO_ARG_DOPPLER_FACTOR:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_get_doppler_factor(sound);
		break;
	case W_MINIAUDIO_ARG_ATTENUATION: {
		ma_attenuation_model model = ma_sound_get_attenuation_model(sound);
		if (model == ma_attenuation_model_none) {
			// there is no `none` word - the real none value is used instead
			*type = RXT_NONE;
			break;
		}
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_INVERSE + model - 1];
		break;
	}
	case W_MINIAUDIO_ARG_POSITIONING:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_ABSOLUTE + ma_sound_get_positioning(sound)];
		break;
		
	case W_MINIAUDIO_ARG_OUTPUTS:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_output_bus_count((ma_node*)sound);
		break;
	default:
		return PE_BAD_SELECT;	
	}

	return PE_USE;
}
int MASound_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_sound* sound = (ma_sound*)HOB_DATA(hob);
	ma_engine* engine;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	ma_uint64 frames;
	ma_result r = MA_SUCCESS;
	ma_vec3f pos;
	ma_node *node;

	switch (word) {
	case W_MINIAUDIO_ARG_VOLUME:
		switch (*type) {
		case RXT_DECIMAL:
		case RXT_PERCENT:
			ma_sound_set_volume(sound, (float)arg->dec64);
			break;
		case RXT_INTEGER:
			ma_sound_set_volume(sound, (float)arg->int64);
			break;
		default: 
			return PE_BAD_SET_TYPE;
		}
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		if (*type == RXT_INTEGER) arg->dec64 = (double)arg->int64;
		else if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_set_volume(sound, ma_volume_db_to_linear((float)arg->dec64));
		break;
	case W_MINIAUDIO_ARG_CURSOR:
		if (*type != RXT_INTEGER) return PE_BAD_SET_TYPE;
		if (arg->int64 < 0) arg->int64 = 0;
		ma_sound_seek_to_pcm_frame(sound, arg->uint64);
		break;
	case W_MINIAUDIO_ARG_TIME:
		if (*type != RXT_TIME) return PE_BAD_SET_TYPE;
		if (arg->int64 < 0) return PE_BAD_SET;
		engine = ma_sound_get_engine(sound);
		frames = (arg->uint64 * ma_engine_get_sample_rate(engine)) / 1000000000;
		ma_sound_seek_to_pcm_frame(sound, frames);
		break;
	case W_MINIAUDIO_ARG_POSITION:
		if (*type != RXT_PAIR) return PE_BAD_SET_TYPE;
		pos = ma_sound_get_position(sound);
		ma_sound_set_position(sound, arg->dec32a, arg->dec32b, pos.z);
		break;
	case W_MINIAUDIO_ARG_PAN:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_set_pan(sound, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_PAN_MODE: {
		u32 w;
		if (*type != RXT_WORD) return PE_BAD_SET_TYPE;
		w = RL_FIND_WORD(Miniaudio_type_words, (REBCNT)arg->int64);
		if (w < W_MINIAUDIO_TYPE_BALANCE || w > W_MINIAUDIO_TYPE_PAN) return PE_BAD_SET;
		ma_sound_set_pan_mode(sound, (ma_pan_mode)(w - W_MINIAUDIO_TYPE_BALANCE));
		break;
	}
	case W_MINIAUDIO_ARG_PITCH:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_set_pitch(sound, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_SPATIALIZE:
		if (*type != RXT_LOGIC) return PE_BAD_SET_TYPE;
		ma_sound_set_spatialization_enabled(sound, arg->int32a);
		break;
	case W_MINIAUDIO_ARG_IS_LOOPING:
		if (*type != RXT_LOGIC) return PE_BAD_SET_TYPE;
		ma_sound_set_looping(sound, arg->int32a);
		break;

	case W_MINIAUDIO_ARG_START:
	case W_MINIAUDIO_ARG_STOP:
		if (arg->int64 < 0) return PE_BAD_SET; // allow only positive time
		if   (*type == RXT_INTEGER) frames = abs_sound_frames(arg, sound);
		else if (*type == RXT_TIME) frames = abs_sound_time_to_frames(arg, sound);
		else return PE_BAD_SET_TYPE;
		if (word == W_MINIAUDIO_ARG_START)
			ma_sound_set_start_time_in_pcm_frames(sound, frames);
		else
			ma_sound_set_stop_time_in_pcm_frames(sound, frames);
		break;

	case W_MINIAUDIO_ARG_X:
	case W_MINIAUDIO_ARG_Y:
	case W_MINIAUDIO_ARG_Z:
		*type = RXT_DECIMAL;
		pos = ma_sound_get_position(sound);
		switch(word) {
		case W_MINIAUDIO_ARG_X: pos.x = (float)arg->dec64; break; 
		case W_MINIAUDIO_ARG_Y: pos.y = (float)arg->dec64; break; 
		case W_MINIAUDIO_ARG_Z: pos.z = (float)arg->dec64; break; 
		}
		ma_sound_set_position(sound, pos.x, pos.y, pos.z);

		break;

	//-- spatialization ------------------------------------------------
	case W_MINIAUDIO_ARG_ROLLOFF:
	case W_MINIAUDIO_ARG_MIN_DISTANCE:
	case W_MINIAUDIO_ARG_MAX_DISTANCE:
	case W_MINIAUDIO_ARG_MIN_GAIN:
	case W_MINIAUDIO_ARG_MAX_GAIN:
	case W_MINIAUDIO_ARG_DOPPLER_FACTOR: {
		float value;
		switch (*type) {
		case RXT_DECIMAL:
		case RXT_PERCENT:  value = (float)arg->dec64; break;
		case RXT_INTEGER:  value = (float)arg->int64; break;
		default: return PE_BAD_SET_TYPE;
		}
		if (value < 0) return PE_BAD_SET;
		switch (word) {
		case W_MINIAUDIO_ARG_ROLLOFF:        ma_sound_set_rolloff(sound, value);        break;
		case W_MINIAUDIO_ARG_MIN_DISTANCE:   ma_sound_set_min_distance(sound, value);   break;
		case W_MINIAUDIO_ARG_MAX_DISTANCE:   ma_sound_set_max_distance(sound, value);   break;
		case W_MINIAUDIO_ARG_MIN_GAIN:       ma_sound_set_min_gain(sound, value);       break;
		case W_MINIAUDIO_ARG_MAX_GAIN:       ma_sound_set_max_gain(sound, value);       break;
		case W_MINIAUDIO_ARG_DOPPLER_FACTOR: ma_sound_set_doppler_factor(sound, value); break;
		}
		break;
	}
	case W_MINIAUDIO_ARG_ATTENUATION: {
		u32 w;
		if (*type == RXT_NONE) {
			ma_sound_set_attenuation_model(sound, ma_attenuation_model_none);
			break;
		}
		if (*type != RXT_WORD) return PE_BAD_SET_TYPE;
		w = RL_FIND_WORD(Miniaudio_type_words, (REBCNT)arg->int64);
		if (w < W_MINIAUDIO_TYPE_INVERSE || w > W_MINIAUDIO_TYPE_EXPONENTIAL) return PE_BAD_SET;
		ma_sound_set_attenuation_model(sound, (ma_attenuation_model)(w - W_MINIAUDIO_TYPE_INVERSE + 1));
		break;
	}
	case W_MINIAUDIO_ARG_POSITIONING: {
		u32 w;
		if (*type != RXT_WORD) return PE_BAD_SET_TYPE;
		w = RL_FIND_WORD(Miniaudio_type_words, (REBCNT)arg->int64);
		if (w < W_MINIAUDIO_TYPE_ABSOLUTE || w > W_MINIAUDIO_TYPE_RELATIVE) return PE_BAD_SET;
		ma_sound_set_positioning(sound, (ma_positioning)(w - W_MINIAUDIO_TYPE_ABSOLUTE));
		break;
	}

	case W_MINIAUDIO_ARG_OUTPUT:
		if (*type == RXT_NONE) {
			ma_node_detach_output_bus(sound, 0);
			break;
		}
		if (
			*type != RXT_HANDLE ||
			! arg->handle.hob   || 
			!(arg->handle.type == Handle_MADelay || arg->handle.type == Handle_MAEngine)
		) return PE_BAD_SET_TYPE;
		
		if (arg->handle.type == Handle_MADelay) {
			node = (ma_node*)HOB_DATA(arg->handle.hob);
		} else {
			engine = (ma_engine*)HOB_DATA(arg->handle.hob);
			node = ma_node_graph_get_endpoint(&engine->nodeGraph);
		}
		r = ma_node_attach_output_bus(sound, 0, node, 0);
		break;

	default:
		return PE_BAD_SET;	
	}
	if (r != MA_SUCCESS) return PE_BAD_SET;
	return PE_OK;
}


int MAGroup_free(void* hndl) {
	REBHOB *hob;
	if (!hndl) return 0;
	hob = (REBHOB *)hndl;
	debug_print("release sound group: %p is referenced: %i\n", HOB_DATA(hob), IS_MARK_HOB(hob) != 0);

	ma_sound_group *group = (ma_sound_group*)HOB_DATA(hob);

	// Don't release it, if not referenced but still playing...
	if(!IS_MARK_HOB(hob) && ma_sound_group_is_playing(group)) {
		debug_print("preventing group release?\n");
		MARK_HOB(hob);
		return 0;
	}

	UNMARK_HOB(hob);
	ma_sound_group_uninit(group);
	if (hob->series) {
		RESET_SERIES(hob->series);
		hob->series = NULL;
	}
	return 0;
}
int MAGroup_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_sound_group* group = (ma_sound_group*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	ma_uint64 frames;
	ma_uint32 sampleRate;
	ma_vec3f pos;

	switch (word) {
	case W_MINIAUDIO_ARG_VOLUME:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_group_get_volume(group);
		break;
	case W_MINIAUDIO_ARG_FADE_VOLUME:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_group_get_current_fade_volume(group);
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_volume_linear_to_db(ma_sound_group_get_volume(group));
		break;
	case W_MINIAUDIO_ARG_POSITION:
		*type = RXT_PAIR;
		pos = ma_sound_group_get_position(group);
		arg->dec32a = pos.x;
		arg->dec32b = pos.y;
		break;
	case W_MINIAUDIO_ARG_TIME:
		*type = RXT_TIME;
		frames = ma_sound_group_get_time_in_pcm_frames(group);
		sampleRate = ma_engine_get_sample_rate(ma_sound_group_get_engine(group));
		arg->uint64 = (frames * 1000000000) / sampleRate;
		break;
	case W_MINIAUDIO_ARG_PAN:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_group_get_pan(group);
		break;
	case W_MINIAUDIO_ARG_PAN_MODE:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_BALANCE + ma_sound_group_get_pan_mode(group)];
		break;
	case W_MINIAUDIO_ARG_PITCH:
		*type = RXT_DECIMAL;
		arg->dec64 = ma_sound_group_get_pitch(group);
		break;
	case W_MINIAUDIO_ARG_SAMPLE_RATE:
		*type = RXT_INTEGER;
		arg->int64 = ma_engine_get_sample_rate(ma_sound_get_engine(group));
		break;
	case W_MINIAUDIO_ARG_SPATIALIZE:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_group_is_spatialization_enabled(group);
		break;
	case W_MINIAUDIO_ARG_IS_PLAYING:
		*type = RXT_LOGIC;
		arg->int32a = ma_sound_group_is_playing(group);
		break;
	case W_MINIAUDIO_ARG_START:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_state_time(group, ma_node_state_started);
		break;	
	case W_MINIAUDIO_ARG_STOP:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_state_time(group, ma_node_state_stopped);
		break;

	case W_MINIAUDIO_ARG_X:
		*type = RXT_DECIMAL;
		pos = ma_sound_group_get_position(group);
		arg->dec64 = pos.x;
		break;
	case W_MINIAUDIO_ARG_Y:
		*type = RXT_DECIMAL;
		pos = ma_sound_group_get_position(group);
		arg->dec64 = pos.y;
		break;
	case W_MINIAUDIO_ARG_Z:
		*type = RXT_DECIMAL;
		pos = ma_sound_group_get_position(group);
		arg->dec64 = pos.z;
		break;
	case W_MINIAUDIO_ARG_OUTPUTS:
		*type = RXT_INTEGER;
		arg->uint64 = ma_node_get_output_bus_count((ma_node*)group);
		break;
	case W_MINIAUDIO_ARG_RESOURCES:
		*type = RXT_BLOCK;
		arg->series = hob->series;
		arg->index = 0;
		break;

	default:
		return PE_BAD_SELECT;	
	}

	return PE_USE;
}
int MAGroup_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_sound_group* group = (ma_sound_group*)HOB_DATA(hob);
	ma_engine* engine;
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	ma_uint64 frames;
	ma_result r = MA_SUCCESS;
	ma_vec3f pos;
	ma_node *node;

	switch (word) {
	case W_MINIAUDIO_ARG_VOLUME:
		switch (*type) {
		case RXT_DECIMAL:
		case RXT_PERCENT:
			ma_sound_group_set_volume(group, (float)arg->dec64);
			break;
		case RXT_INTEGER:
			ma_sound_group_set_volume(group, (float)arg->int64);
			break;
		default: 
			return PE_BAD_SET_TYPE;
		}
		break;
	case W_MINIAUDIO_ARG_GAIN_DB:
		if (*type == RXT_INTEGER) arg->dec64 = (double)arg->int64;
		else if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_group_set_volume(group, ma_volume_db_to_linear((float)arg->dec64));
		break;
	case W_MINIAUDIO_ARG_POSITION:
		if (*type != RXT_PAIR) return PE_BAD_SET_TYPE;
		pos = ma_sound_group_get_position(group);
		ma_sound_group_set_position(group, arg->dec32a, arg->dec32b, pos.z);
		break;
	case W_MINIAUDIO_ARG_PAN:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_group_set_pan(group, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_PAN_MODE: {
		u32 w;
		if (*type != RXT_WORD) return PE_BAD_SET_TYPE;
		w = RL_FIND_WORD(Miniaudio_type_words, (REBCNT)arg->int64);
		if (w < W_MINIAUDIO_TYPE_BALANCE || w > W_MINIAUDIO_TYPE_PAN) return PE_BAD_SET;
		ma_sound_group_set_pan_mode(group, (ma_pan_mode)(w - W_MINIAUDIO_TYPE_BALANCE));
		break;
	}
	case W_MINIAUDIO_ARG_PITCH:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_sound_group_set_pitch(group, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_SPATIALIZE:
		if (*type != RXT_LOGIC) return PE_BAD_SET_TYPE;
		ma_sound_group_set_spatialization_enabled(group, arg->int32a);
		break;

	case W_MINIAUDIO_ARG_START:
	case W_MINIAUDIO_ARG_STOP:
		if (arg->int64 < 0) return PE_BAD_SET; // allow only positive time
		if   (*type == RXT_INTEGER) frames = abs_sound_frames(arg, group);
		else if (*type == RXT_TIME) frames = abs_sound_time_to_frames(arg, group);
		else return PE_BAD_SET_TYPE;
		if (word == W_MINIAUDIO_ARG_START)
			ma_sound_group_set_start_time_in_pcm_frames(group, frames);
		else
			ma_sound_group_set_stop_time_in_pcm_frames(group, frames);
		break;

	case W_MINIAUDIO_ARG_X:
	case W_MINIAUDIO_ARG_Y:
	case W_MINIAUDIO_ARG_Z:
		*type = RXT_DECIMAL;
		pos = ma_sound_group_get_position(group);
		switch(word) {
		case W_MINIAUDIO_ARG_X: pos.x = (float)arg->dec64; break; 
		case W_MINIAUDIO_ARG_Y: pos.y = (float)arg->dec64; break; 
		case W_MINIAUDIO_ARG_Z: pos.z = (float)arg->dec64; break; 
		}
		ma_sound_group_set_position(group, pos.x, pos.y, pos.z);

		break;

	case W_MINIAUDIO_ARG_OUTPUT:
		if (*type == RXT_NONE) {
			ma_node_detach_output_bus(group, 0);
			break;
		}
		if (
			*type != RXT_HANDLE ||
			! arg->handle.hob   || 
			!(arg->handle.type == Handle_MADelay || arg->handle.type == Handle_MAEngine)
		) return PE_BAD_SET_TYPE;
		
		if (arg->handle.type == Handle_MADelay) {
			node = (ma_node*)HOB_DATA(arg->handle.hob);
		} else {
			engine = (ma_engine*)HOB_DATA(arg->handle.hob);
			node = ma_node_graph_get_endpoint(&engine->nodeGraph);
		}
		r = ma_node_attach_output_bus(group, 0, node, 0);
		break;

	default:
		return PE_BAD_SET;	
	}
	if (r != MA_SUCCESS) return PE_BAD_SET;
	return PE_OK;
}


int MANoise_free(void* hndl) {
	if (hndl != NULL) {
		debug_print("release noise: %p\n", hndl);
		ma_noise_uninit((ma_noise*)hndl, NULL);
	}
	return 0;
}
int MANoise_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_noise* noise = (ma_noise*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_AMPLITUDE:
		*type = RXT_DECIMAL;
		arg->dec64 = noise->config.amplitude;
		break;
	case W_MINIAUDIO_ARG_TYPE:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_WHITE + noise->config.type];
		break;
	case W_MINIAUDIO_ARG_FORMAT:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_UNKNOWN + noise->config.format];
		break;
	default:
		return PE_BAD_SELECT;	
	}
	return PE_USE;
}
int MANoise_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_noise* noise = (ma_noise*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_AMPLITUDE:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_noise_set_amplitude(noise, arg->dec64);
		break;
	default:
		return PE_BAD_SET;	
	}
	return PE_OK;
}


int MAWaveform_free(void* hndl) {
	if (hndl != NULL) {
		debug_print("release waveform: %p\n", hndl);
		ma_waveform_uninit((ma_waveform*)hndl);
	}
	return 0;
}
int MAWaveform_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_waveform* waveform = (ma_waveform*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	//printf("MAWaveform_get_path word: %u\n", word);
	switch (word) {
	case W_MINIAUDIO_ARG_AMPLITUDE:
		*type = RXT_DECIMAL;
		arg->dec64 = waveform->config.amplitude;
		break;
	case W_MINIAUDIO_ARG_FREQUENCY:
		*type = RXT_DECIMAL;
		arg->dec64 = waveform->config.frequency;
		break;
	case W_MINIAUDIO_ARG_TYPE:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_SINE + waveform->config.type];
		break;
		break;
	case W_MINIAUDIO_ARG_FORMAT:
		*type = RXT_WORD;
		arg->int64 = Miniaudio_type_words[W_MINIAUDIO_TYPE_UNKNOWN + waveform->config.format];
		break;
	default:
		return PE_BAD_SELECT;	
	}
	return PE_USE;
}
int MAWaveform_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_waveform* waveform = (ma_waveform*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_AMPLITUDE:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_waveform_set_amplitude(waveform, arg->dec64);
		break;
	case W_MINIAUDIO_ARG_FREQUENCY:
		if (*type != RXT_DECIMAL) return PE_BAD_SET_TYPE;
		ma_waveform_set_frequency(waveform, arg->dec64);
		break;
	default:
		return PE_BAD_SET;	
	}
	return PE_OK;
}


int MADelay_free(void* hndl) {
	if (hndl != NULL) {
		debug_print("release delay: %p\n", hndl);
		ma_delay_node_uninit((ma_delay_node*)hndl, NULL);
	}
	return 0;
}
int MADelay_get_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_delay_node* node = (ma_delay_node*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_DELAY:
		*type = RXT_INTEGER;
		arg->uint64 = node->delay.config.delayInFrames;
		break;
	case W_MINIAUDIO_ARG_DECAY:
		*type = RXT_DECIMAL;
		arg->dec64 = node->delay.config.decay;
		break;
	case W_MINIAUDIO_ARG_DRY:
		*type = RXT_DECIMAL;
		arg->dec64 = node->delay.config.dry;
		break;
	case W_MINIAUDIO_ARG_WET:
		*type = RXT_DECIMAL;
		arg->dec64 = node->delay.config.wet;
		break;
	default:
		return PE_BAD_SELECT;	
	}
	return PE_USE;
}
int MADelay_set_path(REBHOB *hob, REBCNT word, REBCNT *type, RXIARG *arg) {
	ma_delay_node* node = (ma_delay_node*)HOB_DATA(hob);
	word = RL_FIND_WORD(Miniaudio_arg_words, word);
	switch (word) {
	case W_MINIAUDIO_ARG_DECAY:
		if (*type != RXT_DECIMAL && *type != RXT_PERCENT) return PE_BAD_SET_TYPE;
		ma_delay_set_decay(&node->delay, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_DRY:
		if (*type != RXT_DECIMAL && *type != RXT_PERCENT) return PE_BAD_SET_TYPE;
		ma_delay_set_dry(&node->delay, (float)arg->dec64);
		break;
	case W_MINIAUDIO_ARG_WET:
		if (*type != RXT_DECIMAL && *type != RXT_PERCENT) return PE_BAD_SET_TYPE;
		ma_delay_set_wet(&node->delay, (float)arg->dec64);
		break;
	default:
		return PE_BAD_SET;	
	}
	return PE_OK;
}



COMMAND cmd_miniaudio_version(RXIFRM *frm, void *ctx) {
	RXA_TYPE(frm, 1) = RXT_TUPLE;
	RXA_TUPLE(frm, 1)[0] = MA_VERSION_MAJOR;
	RXA_TUPLE(frm, 1)[1] = MA_VERSION_MINOR;
	RXA_TUPLE(frm, 1)[2] = MA_VERSION_REVISION;
	RXA_TUPLE_LEN(frm, 1) = 3;
	return RXR_VALUE;
}


COMMAND cmd_miniaudio_get_devices(RXIFRM *frm, void *ctx) {
	ASSERT_CONTEXT();

	ma_device_info* pPlaybackDeviceInfos;
	ma_uint32 playbackDeviceCount;
	ma_device_info* pCaptureDeviceInfos;
	ma_uint32 captureDeviceCount;
	ma_uint32 iDevice, iData;

	if (MA_SUCCESS != ma_context_get_devices(&gContext, &pPlaybackDeviceInfos, &playbackDeviceCount, &pCaptureDeviceInfos, &captureDeviceCount)) {
		RETURN_ERROR("Failed to retrieve device information.");
	}
	REBLEN len;
	REBSER *str = RL_MAKE_STRING(1000, FALSE); // temporary 1024 bytes.. can be extended automatically
	RXA_TYPE(frm, 1) = RXT_STRING;
	RXA_INDEX(frm, 1) = 0;

	APPEND_STRING(str, "\nplayback:  [\n");

	//printf("Playback Devices\n");
	for (iDevice = 0; iDevice < playbackDeviceCount; ++iDevice) {
		//printf("    %u: %s %u\n", iDevice, pPlaybackDeviceInfos[iDevice].name, pPlaybackDeviceInfos[iDevice].nativeDataFormatCount);
		APPEND_STRING(str, " \"%s\"\n", pPlaybackDeviceInfos[iDevice].name);
		for (iData = 0; iData < pPlaybackDeviceInfos[iDevice].nativeDataFormatCount; ++iData) {
		//	printf("        %u\n",          pPlaybackDeviceInfos[iDevice].nativeDataFormats[iData].sampleRate);
		}
	}	

	//printf("\n");

	APPEND_STRING(str, "]\ncapture: [\n");
	//printf("Capture Devices\n");
	for (iDevice = 0; iDevice < captureDeviceCount; ++iDevice) {
		APPEND_STRING(str, " \"%s\"\n", pCaptureDeviceInfos[iDevice].name);
		//printf("    %u: %s\n", iDevice, pCaptureDeviceInfos[iDevice].name);
	}

	APPEND_STRING(str, "]\n");

	// Convert UTF-8 output to Rebol string...
	RXA_SERIES(frm, 1) = RL_DECODE_UTF_STRING(SERIES_DATA(str), SERIES_TAIL(str), 8, 0, 0);

	return RXR_VALUE;
}

COMMAND cmd_miniaudio_init_playback(RXIFRM *frm, void *ctx) {
	ASSERT_CONTEXT();

	REBHOB* hob;
	ma_result result;
	ma_device_info* pPlaybackDeviceInfos;
	ma_uint32 playbackDeviceCount;
	ma_uint32 iChosenDevice;
	ma_device_config deviceConfig;
	ma_engine_config engineConfig;
	MAContext *context;

	result = ma_context_get_devices(&gContext, &pPlaybackDeviceInfos, &playbackDeviceCount, NULL, NULL);
	if (result != MA_SUCCESS) {
		RETURN_ERROR("Failed to enumerate playback devices.");
	}

	iChosenDevice = (ma_uint32)(RXA_INT64(frm, 1) - 1);
	if (iChosenDevice < 0 || iChosenDevice >= playbackDeviceCount) {
		RETURN_ERROR("Invalid device index value.");
	}

	hob = RL_MAKE_HANDLE_CONTEXT(Handle_MAEngine);
	if (hob == NULL) return RXR_NONE;
	context = (MAContext*)HOB_DATA(hob);
	context->engine = malloc(sizeof(ma_engine));
	context->device = malloc(sizeof(ma_device));

	deviceConfig = ma_device_config_init(ma_device_type_playback);
	deviceConfig.periodSizeInMilliseconds = (ma_uint32)RXA_UINT64(frm, 6);;
	deviceConfig.playback.pDeviceID = &pPlaybackDeviceInfos[iChosenDevice].id;
	deviceConfig.playback.format    = gResourceManager.config.decodedFormat;
	deviceConfig.playback.channels  = (ma_uint32)RXA_INT64(frm, 4);
	deviceConfig.sampleRate         = gResourceManager.config.decodedSampleRate;
	deviceConfig.dataCallback       = data_callback;
	deviceConfig.pUserData          = context;

	result = ma_device_init(&gContext, &deviceConfig, context->device);
	if (result != MA_SUCCESS) {
		debug_print("Failed to initialize device for %s.\n", pPlaybackDeviceInfos[iChosenDevice].name);
		RETURN_ERROR("Failed to initialize device.");
	}

	engineConfig = ma_engine_config_init();
	engineConfig.pDevice          = context->device;
	engineConfig.pResourceManager = &gResourceManager;
	engineConfig.noAutoStart      = RXA_REF(frm, 2);

	result = ma_engine_init(&engineConfig, context->engine);
	if (result != MA_SUCCESS) {
		debug_print("Failed to initialize engine for %s.\n", pPlaybackDeviceInfos[iChosenDevice].name);
		ma_device_uninit(context->device);
		RETURN_ERROR("Failed to initialize engine.");
	}

	pEngine = context;
	pEngineHob = hob;
	hob->series = RL_MAKE_BLOCK(10); // for keeping references to sound handles

	if (RXA_REF(frm, 7)) {
		// on-data callback
		CLEAR(&context->callback, sizeof(context->callback));
		context->callback.obj  = RXA_OBJECT(frm, 8);
		context->callback.word = RXA_WORD(frm, 9);
	}

	RETURN_HANDLE(hob);
}


COMMAND cmd_miniaudio_play(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	ma_sound_group *group = NULL;
	ma_uint32 flags = 0;
	REBHOB* hob = NULL;
	REBI64 frames;
	REBSER* ser;
	REBSER* blk;

	ASSERT_ENGINE();

	if (RXA_REF(frm, 8)) {
		group = ARG_MAGroup(9);
		if (!group) RETURN_ERROR("Invalid group handle.");
	}

	if (RXA_TYPE(frm, 1) == RXT_FILE) {
		hob = RL_MAKE_HANDLE_CONTEXT(Handle_MASound);
		if (hob == NULL) return RXR_NONE;
		sound = (ma_sound*)HOB_DATA(hob);

		if (RXA_REF(frm, 2)) flags |= MA_SOUND_FLAG_STREAM;
		if (MA_SUCCESS != sound_init_from_arg(&RXA_ARG(frm, 1), &ser, flags, group, NULL, sound))
			RETURN_ERROR("Failed to initialize the sound from file.");

		// store the full path of the source file in the handle
		hob->series = RL_MAKE_BLOCK(1);
		RXA_SERIES(frm, 1) = ser;
		RXA_INDEX(frm, 1) = 0;
		RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXT_FILE);

	} else if (ARG_Is_MASound(1)) {
		sound = ARG_MASound(1);
	} else if (ARG_Is_DataSource(1)) {
		ma_data_source *source = ARG_DataSource(1);

		hob = RL_MAKE_HANDLE_CONTEXT(Handle_MASound);
		if (hob == NULL) return RXR_NONE;
		sound = (ma_sound*)HOB_DATA(hob);
		if (MA_SUCCESS != ma_sound_init_from_data_source(pEngine->engine, source, 0, group, sound))
			RETURN_ERROR("Failed to initialize the sound from a data source.");

		// store the datasource in the sound, so it it markable from GC
		hob->series = RL_MAKE_BLOCK(1);
		RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXT_HANDLE);
	} else {
		return RXR_NONE;
	}

	if (RXA_REF(frm, 4)) ma_sound_set_volume(sound, ARG_Float(5));
	if (MA_SUCCESS != ma_sound_start(sound)) RETURN_ERROR("Failed to start sound");
	ma_sound_set_looping(sound, RXA_REF(frm, 3));

	if (RXA_REF(frm, 6)) { // fade
		if (RXA_TYPE(frm, 7) == RXT_INTEGER) {
			frames = RXA_INT64(frm, 7);
		} else {
			ma_uint64 sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
			frames = (RXA_TIME(frm, 7) * sampleRate) / 1000000000;
		}
		if (frames > 0) {
			ma_sound_set_fade_in_pcm_frames(sound, 0, 1, frames);
		}
	}

	if (hob) {
		RXA_HANDLE(frm, 1)       = hob;
		RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
		RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
		RXA_TYPE(frm, 1) = RXT_HANDLE;

		blk = pEngineHob->series;
		RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);

		if (group) {
			// store the sound reference also in the group
			blk = ARG_Handle_Series(9);
			RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);
		}
	}


	return RXR_VALUE;
}

COMMAND cmd_miniaudio_pause(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	
	sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	ma_sound_stop(sound);
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_start(RXIFRM *frm, void *ctx) {
	ma_sound  *sound;
	MAContext *context;
	ma_uint64 sampleRate;
	ma_uint64 frame = 0;
	REBHOB  *hob = RXA_HANDLE_CONTEXT(frm, 1);
	if (!IS_USED_HOB(hob)) return RXR_FALSE; // already released handle!

	ASSERT_ENGINE();

	if (RXA_HANDLE_TYPE(frm, 1) == Handle_MASound) {
		sound = ARG_MASound(1);
		if (sound == NULL) return RXR_FALSE;

		ma_sound_set_looping(sound, RXA_REF(frm, 2));

		if (RXA_REF(frm, 3)) {
			if (RXA_INT64(frm, 4) < 0) RXA_INT64(frm, 4) = 0;
			if (RXA_TYPE(frm, 4) == RXT_INTEGER) {
				frame = RXA_UINT64(frm, 4);
			} else {
				sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
				frame = (RXA_TIME(frm, 4) * sampleRate) / 1000000000; // rate is per second
			}
		}
		ma_sound_seek_to_pcm_frame(sound, frame);
		// If the stop time is in the past, reset it to the future; otherwise, the sound will not play again.
		// See: https://github.com/mackron/miniaudio/issues/714
		if (ma_node_get_state_time((ma_node*)sound, ma_node_state_stopped) <= ma_engine_get_time_in_pcm_frames(pEngine->engine))
			ma_sound_set_stop_time_in_pcm_frames(sound, ~(ma_uint64)0);

		if (RXA_REF(frm, 7)) { // /at
			if (RXA_INT64(frm, 8) < 0) RXA_INT64(frm, 8) = 0;
			if (RXA_TYPE(frm, 8) == RXT_INTEGER) {
				frame = RXA_UINT64(frm, 8);
			} else {
				sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
				frame = (RXA_TIME(frm, 8) * sampleRate) / 1000000000; // rate is per second
			}
			ma_sound_set_start_time_in_pcm_frames(sound, frame);
		}

		ma_sound_start(sound);

		if (RXA_REF(frm, 5)) { // /fade
			ma_uint64 fade;
			switch(RXA_TYPE(frm, 6)) {
			case RXT_INTEGER:
				fade = (ma_uint64)RXA_INT64(frm, 6);
				if (fade > 0) ma_sound_set_fade_in_pcm_frames(sound, 0, 1, fade);
				break;
			case RXT_TIME:
				fade = RXA_TIME(frm, 6) / 1000000; // time in ms
				if (fade > 0) ma_sound_set_fade_in_milliseconds(sound, 0, 1, fade);
				break;
			}
		}
		return RXR_VALUE;
	}
	else if (RXA_HANDLE_TYPE(frm, 1) == Handle_MAEngine) {
		context = (MAContext*)hob->handle;
		if (RXA_REF(frm, 3)) {
			if (RXA_INT64(frm, 4) < 0) RXA_INT64(frm, 4) = 0; // only positive values
			if (RXA_TYPE(frm, 4) == RXT_INTEGER) {
				frame = RXA_INT64(frm, 4);
			} else {
				sampleRate = ma_engine_get_sample_rate(context->engine);
				frame = (RXA_TIME(frm, 4) * sampleRate) / 1000000000; // rate is per second
			}
			ma_engine_set_time_in_pcm_frames(context->engine, (ma_uint64)frame);
		}
		ma_device_start(context->device);
		return RXR_VALUE;
	}
	else if (RXA_HANDLE_TYPE(frm, 1) == Handle_MAGroup) {
		ma_sound_group *group = (ma_sound_group*)hob->handle;
		// Groups have no cursor, so /seek and /loop are not applicable.
		if (RXA_REF(frm, 2) || RXA_REF(frm, 3))
			RETURN_ERROR("Groups do not support /loop or /seek.");

		if (RXA_REF(frm, 7)) { // /at
			if (RXA_INT64(frm, 8) < 0) RXA_INT64(frm, 8) = 0;
			sampleRate = ma_engine_get_sample_rate(ma_sound_group_get_engine(group));
			if (RXA_TYPE(frm, 8) == RXT_INTEGER) {
				frame = RXA_INT64(frm, 8);
			} else {
				frame = (RXA_TIME(frm, 8) * sampleRate) / 1000000000;
			}
			frame += ma_engine_get_time_in_pcm_frames(ma_sound_group_get_engine(group));
			ma_sound_group_set_start_time_in_pcm_frames(group, frame);
		}

		ma_sound_group_start(group);

		if (RXA_REF(frm, 5)) { // /fade
			ma_uint64 fade;
			switch(RXA_TYPE(frm, 6)) {
			case RXT_INTEGER:
				fade = (ma_uint64)RXA_INT64(frm, 6);
				if (fade > 0) ma_sound_group_set_fade_in_pcm_frames(group, 0, 1, fade);
				break;
			case RXT_TIME:
				fade = RXA_TIME(frm, 6) / 1000000; // time in ms
				if (fade > 0) ma_sound_group_set_fade_in_milliseconds(group, 0, 1, fade);
				break;
			}
		}
		return RXR_VALUE;
	}
	return RXR_FALSE;
}

COMMAND cmd_miniaudio_stop(RXIFRM *frm, void *ctx) {
	ma_sound  *sound;
	MAContext *context;
	REBI64 fade;
	REBHOB  *hob = RXA_HANDLE_CONTEXT(frm, 1);
	if (!IS_USED_HOB(hob)) return RXR_FALSE; // already released handle!

	if (RXA_HANDLE_TYPE(frm, 1) == Handle_MASound) {
		sound = (ma_sound*)hob->handle;
		switch(RXA_TYPE(frm, 3)) {
		case RXT_NONE: ma_sound_stop(sound); break;
		case RXT_INTEGER: ma_sound_stop_with_fade_in_pcm_frames(sound, (ma_uint64)RXA_INT64(frm, 3)); break;
		case RXT_TIME:
			fade = RXA_TIME(frm, 3) / 1000000; // time in ms
			if (fade <= 0) ma_sound_stop(sound);
			ma_sound_stop_with_fade_in_milliseconds(sound, (ma_uint64)fade);
			break;
		}
		return RXR_VALUE;
	}
	else if (RXA_HANDLE_TYPE(frm, 1) == Handle_MAEngine) {
		context = (MAContext*)hob->handle;
		ma_device_stop(context->device);
		return RXR_VALUE;
	}
	else if (RXA_HANDLE_TYPE(frm, 1) == Handle_MAGroup) {
		ma_sound_group *group = (ma_sound_group*)hob->handle;
		switch(RXA_TYPE(frm, 3)) {
		case RXT_NONE: ma_sound_group_stop(group); break;
		// ma_sound_group is a typedef of ma_sound and miniaudio does not
		// alias the faded stop for groups, so the sound version is used.
		case RXT_INTEGER: ma_sound_stop_with_fade_in_pcm_frames(group, (ma_uint64)RXA_INT64(frm, 3)); break;
		case RXT_TIME:
			fade = RXA_TIME(frm, 3) / 1000000; // time in ms
			if (fade <= 0) ma_sound_group_stop(group);
			else ma_sound_stop_with_fade_in_milliseconds(group, (ma_uint64)fade);
			break;
		}
		return RXR_VALUE;
	}
	return RXR_FALSE;
}

COMMAND cmd_miniaudio_fade(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	REBI64 frames;
	float volumeBeg, volumeEnd;

	sound  = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	if (RXA_TYPE(frm, 2) == RXT_INTEGER) {
		frames = RXA_INT64(frm, 2);
	} else {
		ma_uint64 sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
		frames = (RXA_TIME(frm, 2) * sampleRate) / 1000000000;
	}

	volumeBeg = ARG_Float(3);
	volumeEnd = ARG_Float(4);

	if (frames < 0) frames = 1;
	//if (volumeBeg == 0.0) ma_sound_set_volume(sound, 0.01);
	//printf("fade from %f to %f in %llu\n", ma_sound_get_volume(sound), volumeEnd, frames);
	ma_sound_set_fade_in_pcm_frames(sound, volumeBeg, volumeEnd, frames);

	return RXR_VALUE;
}

COMMAND cmd_miniaudio_seek(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	ma_uint64 cursor = 0;
	REBI64 frame;

	sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	if (RXA_TYPE(frm, 2) == RXT_INTEGER) {
		frame = RXA_INT64(frm, 2);
	} else {
		ma_uint64 sampleRate = ma_engine_get_sample_rate(ma_sound_get_engine(sound));
		frame = (RXA_TIME(frm, 2) * sampleRate) / 1000000000;
	}
	
	if (RXA_REF(frm, 3)) {
		// relative
		ma_sound_get_cursor_in_pcm_frames(sound, &cursor);
		frame += cursor;
	}
	if (frame < 0) frame = 0;

	ma_sound_seek_to_pcm_frame(sound, frame);
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_load(RXIFRM *frm, void *ctx) {
	ma_result result;
	ma_sound *sound;
	ma_sound_group *group = NULL;
	REBHOB* hob;
	REBSER* ser;
	REBSER* blk;

	ASSERT_ENGINE();

	if (RXA_REF(frm, 2)) {
		group = ARG_MAGroup(3);
		if (!group) RETURN_ERROR("Invalid group handle.");
	}

	hob = RL_MAKE_HANDLE_CONTEXT(Handle_MASound);
	if (hob == NULL) return RXR_NONE;
	sound = (ma_sound*)HOB_DATA(hob);

	if (RXA_TYPE(frm, 1) == RXT_BINARY) {
		result = sound_init_from_binary(&RXA_ARG(frm, 1), 0, group, sound);
		if (result != MA_SUCCESS) RETURN_ERROR("Failed to initialize the sound from a binary.");

		// keep the binary itself as the source - it must outlive the sound
		hob->series = RL_MAKE_BLOCK(1);
		RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXT_BINARY);
	} else {
		result = sound_init_from_arg(&RXA_ARG(frm, 1), &ser, 0, group, NULL, sound);	
		if (result != MA_SUCCESS) RETURN_ERROR("Failed to initialize the sound from a file.");
		// store the full path of the source file in the handle
		hob->series = RL_MAKE_BLOCK(1);
		RXA_SERIES(frm, 1) = ser;
		RXA_INDEX(frm, 1) = 0;
		RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXT_FILE);
	}

	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;

	blk = pEngineHob->series;
	RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);

	if (group) {
		// store the sound reference also in the group
		blk = ARG_Handle_Series(3);
		RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);
	}

	return RXR_VALUE;
}


COMMAND cmd_miniaudio_make_noise_node(RXIFRM *frm, void *ctx) {
	ma_noise *noise;
	REBHOB* hob = RL_MAKE_HANDLE_CONTEXT(Handle_MANoise);
	if (hob == NULL) return RXR_NONE;
	noise = (ma_noise*)HOB_DATA(hob);

	REBCNT format = ARG_Int32(6);
	if (!format || format >= ma_format_count) format = ma_format_s16;

	ma_noise_config config = ma_noise_config_init(
		format,        //= format
		1,
		ARG_Int32(1),  //= type
		ARG_Int32(4),  //= seed
		ARG_Double(2)  //= apmplitude
	);

	if (MA_SUCCESS != ma_noise_init(&config, NULL, noise)) return RXR_FALSE;

	hob->series = NULL;
	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;

	return RXR_VALUE;
}

COMMAND cmd_miniaudio_make_waveform_node(RXIFRM *frm, void *ctx) {
	ma_waveform *waveform;

	ASSERT_ENGINE();

	REBHOB* hob = RL_MAKE_HANDLE_CONTEXT(Handle_MAWaveform);
	if (hob == NULL) return RXR_NONE;
	waveform = (ma_waveform*)HOB_DATA(hob);	

	REBCNT format = ARG_Int32(5);
	if (!format || format >= ma_format_count) format = ma_format_s16;

	ma_waveform_config config = ma_waveform_config_init(
		format,        //= format
		1,             //= channels
		ma_engine_get_sample_rate(pEngine->engine),
		ARG_Int32(1),  //= type
		ARG_Double(2), //= apmplitude
		ARG_Double(3)  //= frequency
	);

	if (MA_SUCCESS != ma_waveform_init(&config, waveform)) return RXR_FALSE;

	hob->series = NULL;
	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;

	return RXR_VALUE;
}

COMMAND cmd_miniaudio_make_delay_node(RXIFRM *frm, void *ctx) {
	ma_delay_node *delay;
	ma_uint32 channels;
	ma_uint32 sampleRate;
	ma_uint32 delayInFrames;
	float decay;

	ASSERT_ENGINE();

	REBHOB* hob = RL_MAKE_HANDLE_CONTEXT(Handle_MADelay);
	if (hob == NULL) return RXR_NONE;
	delay = (ma_delay_node*)HOB_DATA(hob);

	channels   = ma_engine_get_channels(pEngine->engine);
	sampleRate = ma_engine_get_sample_rate(pEngine->engine);

	if (RXA_INT64(frm, 1) < 0) RXA_INT64(frm, 1) = 1;
	else if (RXA_TYPE(frm, 1) == RXT_INTEGER) {
		delayInFrames = (ma_uint32)RXA_UINT64(frm, 1);
	} else if (RXA_TYPE(frm, 1) == RXT_DECIMAL) {
		delayInFrames = (ma_uint32)(RXA_DEC64(frm, 1) * sampleRate);
	} else {
		delayInFrames = (ma_uint32)((RXA_TIME(frm, 1) * sampleRate) / 1000000000);
	}

	decay = (float)fmax(0.0, fmin(1.0, ARG_Double(2)));

	ma_delay_node_config config = ma_delay_node_config_init(channels, sampleRate, delayInFrames, decay);

	if (RXA_REF(frm, 3)) config.delay.dry = (float)fmax(0.0, fmin(1.0, ARG_Double(4)));
	if (RXA_REF(frm, 5)) config.delay.wet = (float)fmax(0.0, fmin(1.0, ARG_Double(6)));


	if (MA_SUCCESS != ma_delay_node_init(ma_engine_get_node_graph(pEngine->engine), &config, NULL, delay))
		RETURN_ERROR("Failed to initialize the delay node.");

	/* Connect the output of the delay node to the input of the endpoint. */
	ma_node_attach_output_bus(delay, 0, ma_engine_get_endpoint(pEngine->engine), 0);

	hob->series = NULL;
	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;

	/* Keep the reference to the handle so it is not released by GC */
	REBSER *blk = pEngineHob->series;
	RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);

	return RXR_VALUE;
}


COMMAND cmd_miniaudio_make_buffer_node(RXIFRM *frm, void *ctx) {
	REBHOB *hob;
	REBSER *ser;
	ma_audio_buffer_config config;
	ma_audio_buffer *buffer;
	ma_format format;
	ma_uint32 channels, rate, width;
	ma_uint64 frames;
	REBCNT index, samples;
	size_t offset;
	void *data;

	if (RXA_REF(frm, 2)) {
		if (ARG_Int32(3) < 1) RETURN_ERROR("At least one channel is required.");
		channels = (ma_uint32)ARG_Int32(3);
	} else channels = 1;

	if (RXA_REF(frm, 4)) {
		if (ARG_Int32(5) <= 0) RETURN_ERROR("Invalid sample rate.");
		rate = (ma_uint32)ARG_Int32(5);
	} else {
		// MA_DEFAULT_SAMPLE_RATE lives in the implementation section, so the
		// public standard rate is used when no device is open yet
		rate = pEngine ? ma_engine_get_sample_rate(pEngine->engine)
		               : (ma_uint32)ma_standard_sample_rate_48000;
	}

	if (RXA_TYPE(frm, 1) == RXT_VECTOR) {
		if (RXA_REF(frm, 6))
			RETURN_ERROR("/format is only for binary data - a vector carries its own.");
		ser    = (REBSER*)RXA_VECTOR_SERIES(frm, 1);
		index  = RXA_VECTOR_INDEX(frm, 1);
		format = vector_sample_format(RXA_VECTOR_INFO(frm, 1));
		if (format == ma_format_unknown)
			RETURN_ERROR("Unsupported vector type - use uint8!, int16!, int32! or float32!.");
		width  = RXI_VECTOR_BITS(RXA_VECTOR_INFO(frm, 1)) / 8;
	} else {
		ser    = (REBSER*)RXA_SERIES(frm, 1);
		index  = RXA_INDEX(frm, 1);
		format = RXA_REF(frm, 6) ? (ma_format)ARG_Int32(7) : ma_format_s16;
		if (format <= ma_format_unknown || format >= ma_format_count)
			RETURN_ERROR("Invalid sample format.");
		width  = ma_get_bytes_per_sample(format);
	}

	if (!ser) RETURN_ERROR("Invalid sample data.");
	if (index >= SERIES_TAIL(ser)) RETURN_ERROR("No samples to play.");

	// a vector indexes elements, a binary indexes bytes - the two cannot
	// share one `index * width`
	if (RXA_TYPE(frm, 1) == RXT_VECTOR) {
		offset  = (size_t)index * width;
		samples = SERIES_TAIL(ser) - index;
	} else {
		offset  = index;
		samples = (SERIES_TAIL(ser) - index) / width;
	}
	frames = samples / channels;
	if (frames == 0) RETURN_ERROR("Not enough samples for one frame.");

	data = SERIES_DATA(ser) + offset;

	hob = RL_MAKE_HANDLE_CONTEXT(Handle_MABuffer);
	if (hob == NULL) return RXR_NONE;
	buffer = (ma_audio_buffer*)HOB_DATA(hob);

	config = ma_audio_buffer_config_init(format, channels, frames, data, NULL);
	// NOTE: ma_audio_buffer_config_init does NOT take the sample rate, even
	// though the config has one - left at 0 the engine cannot resample.
	config.sampleRate = rate;

	// _init, not _init_copy: the samples stay in the Rebol series
	if (MA_SUCCESS != ma_audio_buffer_init(&config, buffer))
		RETURN_ERROR("Failed to initialize the audio buffer.");

	LOCK_SERIES(ser);

	// keep the series alive and reachable as `data`
	hob->series = RL_MAKE_BLOCK(1);
	RL_SET_VALUE(hob->series, 0, RXA_ARG(frm, 1), RXA_TYPE(frm, 1));

	RETURN_HANDLE(hob);
}


COMMAND cmd_miniaudio_make_stream_node(RXIFRM *frm, void *ctx) {
	REBHOB *hob;
	ma_pcm_rb *rb;
	ma_format format;
	ma_uint32 channels, rate;
	ma_uint64 frames;

	if (RXA_REF(frm, 2)) {
		if (ARG_Int32(3) < 1) RETURN_ERROR("At least one channel is required.");
		channels = (ma_uint32)ARG_Int32(3);
	} else channels = 1;

	if (RXA_REF(frm, 4)) {
		if (ARG_Int32(5) <= 0) RETURN_ERROR("Invalid sample rate.");
		rate = (ma_uint32)ARG_Int32(5);
	} else {
		rate = pEngine ? ma_engine_get_sample_rate(pEngine->engine)
		               : (ma_uint32)ma_standard_sample_rate_48000;
	}

	format = RXA_REF(frm, 6) ? (ma_format)ARG_Int32(7) : ma_format_s16;
	if (format <= ma_format_unknown || format >= ma_format_count)
		RETURN_ERROR("Invalid sample format.");

	switch (RXA_TYPE(frm, 1)) {
	case RXT_INTEGER:
		if (RXA_INT64(frm, 1) < 0) RETURN_ERROR("Invalid buffer size.");
		frames = RXA_UINT64(frm, 1);
		break;
	default: // RXT_TIME
		if (RXA_TIME(frm, 1) < 0) RETURN_ERROR("Invalid buffer size.");
		frames = (RXA_UINT64(frm, 1) * rate) / 1000000000;
		break;
	}
	if (frames == 0)       RETURN_ERROR("The buffer must hold at least one frame.");
	if (frames > 0xFFFFFFFF) RETURN_ERROR("The buffer is too large.");

	hob = RL_MAKE_HANDLE_CONTEXT(Handle_MAStream);
	if (hob == NULL) return RXR_NONE;
	rb = (ma_pcm_rb*)HOB_DATA(hob);

	if (MA_SUCCESS != ma_pcm_rb_init(format, channels, (ma_uint32)frames, NULL, NULL, rb))
		RETURN_ERROR("Failed to initialize the stream buffer.");

	// NOTE: like ma_audio_buffer_config_init, ma_pcm_rb_init does not take
	// the sample rate - left at 0 the engine cannot resample.
	ma_pcm_rb_set_sample_rate(rb, rate);

	RETURN_HANDLE(hob);
}

COMMAND cmd_miniaudio_write(RXIFRM *frm, void *ctx) {
	ma_pcm_rb *rb;
	REBSER *ser;
	REBCNT index, samples;
	size_t offset;
	ma_format format;
	ma_uint32 channels, bpf, width, written = 0;
	ma_uint64 frames;
	REBYTE *src;

	if (!ARG_Is_MAStream(1)) RETURN_ERROR("Expected a ma-stream handle.");
	rb = (ma_pcm_rb*)(RXA_HANDLE_CONTEXT(frm, 1)->handle);

	format   = ma_pcm_rb_get_format(rb);
	channels = ma_pcm_rb_get_channels(rb);
	width    = ma_get_bytes_per_sample(format);
	bpf      = ma_get_bytes_per_frame(format, channels);

	if (RXA_TYPE(frm, 2) == RXT_VECTOR) {
		ma_format vformat = vector_sample_format(RXA_VECTOR_INFO(frm, 2));
		if (vformat == ma_format_unknown)
			RETURN_ERROR("Unsupported vector type - use uint8!, int16!, int32! or float32!.");
		if (vformat != format)
			RETURN_ERROR("Vector type does not match the stream's sample format.");
		ser   = (REBSER*)RXA_VECTOR_SERIES(frm, 2);
		index = RXA_VECTOR_INDEX(frm, 2);
		if (!ser) RETURN_ERROR("Invalid sample data.");
		// a vector indexes elements
		offset  = (size_t)index * width;
		samples = (index >= SERIES_TAIL(ser)) ? 0 : (SERIES_TAIL(ser) - index);
	} else {
		ser   = (REBSER*)RXA_SERIES(frm, 2);
		index = RXA_INDEX(frm, 2);
		if (!ser) RETURN_ERROR("Invalid sample data.");
		// a binary indexes bytes
		offset  = index;
		samples = (index >= SERIES_TAIL(ser)) ? 0 : ((SERIES_TAIL(ser) - index) / width);
	}

	// nothing to write is not an error - a feed loop may well be idle
	frames = samples / channels;
	src = SERIES_DATA(ser) + offset;

	while (frames > 0) {
		void *dst;
		ma_uint32 chunk = (frames > 0xFFFFFFFF) ? 0xFFFFFFFF : (ma_uint32)frames;
		if (MA_SUCCESS != ma_pcm_rb_acquire_write(rb, &chunk, &dst)) break;
		if (chunk == 0) break; // the buffer is full
		COPY_MEM(dst, src, (size_t)chunk * bpf);
		if (MA_SUCCESS != ma_pcm_rb_commit_write(rb, chunk)) break;
		src     += (size_t)chunk * bpf;
		frames  -= chunk;
		written += chunk;
	}

	RXA_INT64(frm, 1) = written;
	RXA_TYPE(frm, 1)  = RXT_INTEGER;
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_make_group_node(RXIFRM *frm, void *ctx) {
	ma_sound_group *group;

	ASSERT_ENGINE();

	REBHOB* hob = RL_MAKE_HANDLE_CONTEXT(Handle_MAGroup);
	if (hob == NULL) return RXR_NONE;
	group = (ma_sound_group*)HOB_DATA(hob);

	if (MA_SUCCESS != ma_sound_group_init(pEngine->engine, 0, NULL, group))
		RETURN_ERROR("Failed to initialize the sound group.");

	hob->series = RL_MAKE_BLOCK(1);
	RXA_HANDLE(frm, 1)       = hob;
	RXA_HANDLE_TYPE(frm, 1)  = hob->sym;
	RXA_HANDLE_FLAGS(frm, 1) = hob->flags;
	RXA_TYPE(frm, 1) = RXT_HANDLE;

	/* Keep the reference to the handle so it is not released by GC */
	REBSER *blk = pEngineHob->series;
	RL_SET_VALUE(blk, blk->tail, RXA_ARG(frm, 1), RXT_HANDLE);

	return RXR_VALUE;
}




COMMAND cmd_miniaudio_volume(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	float volume;
	
	sound = ARG_MASound(1);
	volume = ARG_Float(2);

	if (sound == NULL) return RXR_FALSE;
	ma_sound_set_volume(sound, volume);
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_volumeq(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	
	sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	RXA_DEC64(frm, 1) = ma_sound_get_volume(sound);
	RXA_TYPE(frm, 1) = RXT_DECIMAL;
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_pan(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	float pan;
	
	sound = ARG_MASound(1);
	pan   = ARG_Float(2);

	if (sound == NULL) return RXR_FALSE;
	ma_sound_set_pan(sound, pan);
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_panq(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	
	sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	RXA_DEC64(frm, 1) = ma_sound_get_pan(sound);
	RXA_TYPE(frm, 1) = RXT_DECIMAL;
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_pitch(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	float pitch;
	
	sound = ARG_MASound(1);
	pitch   = ARG_Float(2);

	if (sound == NULL) return RXR_FALSE;
	ma_sound_set_pitch(sound, pitch);
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_pitchq(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	
	sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;

	RXA_DEC64(frm, 1) = ma_sound_get_pitch(sound);
	RXA_TYPE(frm, 1) = RXT_DECIMAL;
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_looping(RXIFRM *frm, void *ctx) {
	ma_sound *sound;
	
	sound = ARG_MASound(1);

	if (sound == NULL) return RXR_FALSE;
	ma_sound_set_looping(sound, RXA_LOGIC(frm,2));
	return RXR_VALUE;
}

COMMAND cmd_miniaudio_loopingq(RXIFRM *frm, void *ctx) {
	ma_sound *sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;
	return ma_sound_is_looping(sound) ? RXR_TRUE : RXR_FALSE;
}

COMMAND cmd_miniaudio_endq(RXIFRM *frm, void *ctx) {
	ma_sound *sound = ARG_MASound(1);
	if (sound == NULL) return RXR_FALSE;
	return ma_sound_at_end(sound) ? RXR_TRUE : RXR_FALSE;
}