package dev.rizurinn.hiyori.data.anki

import android.content.Context
import android.graphics.Bitmap
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.util.Log
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Extracts Anki media snippets from the active video:
 *
 * - a trimmed `.m4a` audio clip for the subtitle cue (`startMs`–`endMs` plus
 *   configurable padding), remuxed with [MediaExtractor] + [MediaMuxer] so no
 *   re-encode is needed, and
 * - a `.jpg` frame at the cue's start timestamp via [MediaMetadataRetriever].
 *
 * Files live under `cacheDir/anki_media/` and are pruned automatically; they
 * are handed to AnkiDroid through the FileProvider as a readable content URI.
 */
class AnkiMediaExtractor(private val context: Context) {

    /** Files older than this are deleted on every extraction pass. */
    private val maxAgeMs: Long = 7L * 24 * 60 * 60 * 1000

    /**
     * Trimmed audio for [startMs]–[endMs], or null when the video has no readable audio.
     * AAC is copied as it is. Opus, FLAC, AC-3 and others do not fit an `.m4a`, so they are decoded.
     */
    fun clipAudio(videoUri: Uri, startMs: Long, endMs: Long): File? =
        remuxAudio(videoUri, startMs, endMs) ?: decodeAudio(videoUri, startMs, endMs)

    private fun decodeAudio(videoUri: Uri, startMs: Long, endMs: Long): File? {
        val range = clampedRange(startMs, endMs, durationMs(videoUri), paddingMs = DEFAULT_PADDING_MS)
        if (range.isEmpty()) return null
        val target = File(mediaDir(), "hiyori_${System.currentTimeMillis()}_${startMs}.wav")
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        return try {
            extractor.setDataSource(context, videoUri, null)
            val track = (0 until extractor.trackCount).first {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
            extractor.selectTrack(track)
            extractor.seekTo(range.first * 1000L, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val format = extractor.getTrackFormat(track)
            val decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()
            val pcm = java.io.ByteArrayOutputStream()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var idle = 0
            while (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM == 0 && idle < 200) {
                if (!inputDone) {
                    val input = decoder.dequeueInputBuffer(10_000)
                    if (input >= 0) {
                        val size = extractor.readSampleData(decoder.getInputBuffer(input)!!, 0)
                        inputDone = size < 0 || extractor.sampleTime > range.last * 1000L
                        if (inputDone) {
                            decoder.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        } else {
                            decoder.queueInputBuffer(input, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val output = decoder.dequeueOutputBuffer(info, 10_000)
                if (output < 0) { idle++; continue }
                idle = 0
                if (info.presentationTimeUs >= range.first * 1000L) {
                    val bytes = ByteArray(info.size)
                    decoder.getOutputBuffer(output)!!.apply { position(info.offset) }.get(bytes)
                    pcm.write(bytes)
                }
                decoder.releaseOutputBuffer(output, false)
            }
            val out = decoder.outputFormat
            val encoding = if (out.containsKey(MediaFormat.KEY_PCM_ENCODING)) out.getInteger(MediaFormat.KEY_PCM_ENCODING) else AudioFormat.ENCODING_PCM_16BIT
            if (pcm.size() == 0 || encoding != AudioFormat.ENCODING_PCM_16BIT) return null
            target.writeBytes(
                monoWav(pcm.toByteArray(), out.getInteger(MediaFormat.KEY_CHANNEL_COUNT), out.getInteger(MediaFormat.KEY_SAMPLE_RATE)),
            )
            target
        } catch (error: Exception) {
            Log.w("Hiyori", "Audio clip failed", error)
            target.delete()
            null
        } finally {
            runCatching { codec?.release() }
            extractor.release()
        }
    }

    private fun remuxAudio(videoUri: Uri, startMs: Long, endMs: Long): File? {
        val range = clampedRange(startMs, endMs, durationMs(videoUri), paddingMs = DEFAULT_PADDING_MS)
        if (range.isEmpty()) return null
        val target = File(mediaDir(), "hiyori_${System.currentTimeMillis()}_${startMs}.m4a")
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        return try {
            extractor.setDataSource(context, videoUri, null)
            val trackIndex = (0 until extractor.trackCount).firstOrNull { index ->
                extractor.getTrackFormat(index)
                    .getString(MediaFormat.KEY_MIME)
                    ?.startsWith("audio/") == true
            } ?: return null
            extractor.selectTrack(trackIndex)
            val format = extractor.getTrackFormat(trackIndex)
            if (format.getString(MediaFormat.KEY_MIME) != MediaFormat.MIMETYPE_AUDIO_AAC) return null
            muxer = MediaMuxer(target.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outTrack = muxer.addTrack(format)
            muxer.start()
            extractor.seekTo(range.first * 1000L, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val maxSize = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
            } else {
                256 * 1024
            }
            val buffer = ByteBuffer.allocate(maxSize.coerceAtLeast(256 * 1024))
            val info = android.media.MediaCodec.BufferInfo()
            var written = 0
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val timeUs = extractor.sampleTime
                if (timeUs > range.last * 1000L) break
                buffer.position(0)
                buffer.limit(size)
                val flags = when {
                    extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0 ->
                        android.media.MediaCodec.BUFFER_FLAG_KEY_FRAME
                    extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_PARTIAL_FRAME != 0 ->
                        android.media.MediaCodec.BUFFER_FLAG_PARTIAL_FRAME
                    else -> 0
                }
                info.set(0, size, timeUs, flags)
                muxer.writeSampleData(outTrack, buffer, info)
                written++
                if (!extractor.advance()) break
            }
            extractor.release()
            muxer.stop()
            muxer.release()
            muxer = null
            if (written == 0) {
                target.delete()
                null
            } else {
                target
            }
        } catch (error: Throwable) {
            runCatching { muxer?.release() }
            target.delete()
            null
        } finally {
            runCatching { extractor.release() }
        }
    }

    /** JPEG frame at [positionMs], or null when the video cannot be decoded. */
    fun frame(videoUri: Uri, positionMs: Long): File? {
        val retriever = MediaMetadataRetriever()
        val target = File(mediaDir(), "hiyori_${System.currentTimeMillis()}_${positionMs}.jpg")
        return try {
            retriever.setDataSource(context, videoUri)
            val positionUs = positionMs.coerceAtLeast(0) * 1000L
            // The nearest keyframe can be ten seconds away, in another scene; use it only as a fallback.
            val bitmap: Bitmap = retriever.getFrameAtTime(positionUs, MediaMetadataRetriever.OPTION_CLOSEST)
                ?: retriever.getFrameAtTime(positionUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            target.outputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, stream)
            }
            bitmap.recycle()
            if (target.length() > 0) target else {
                target.delete()
                null
            }
        } catch (error: Throwable) {
            target.delete()
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    /** Deletes snippets older than [maxAgeMs]; returns how many files were removed. */
    fun pruneStale(nowMs: Long = System.currentTimeMillis()): Int {
        val directory = mediaDir()
        val files = directory.listFiles() ?: return 0
        var removed = 0
        for (file in files) {
            if (nowMs - file.lastModified() > maxAgeMs && file.delete()) removed++
        }
        return removed
    }

    fun mediaDir(): File = File(context.cacheDir, DIR).apply { mkdirs() }

    private fun durationMs(uri: Uri): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0
        } catch (error: Throwable) {
            0
        } finally {
            runCatching { retriever.release() }
        }
    }

    companion object {
        /** 16-bit interleaved [pcm] mixed down to one channel, with a WAV header. */
        fun monoWav(pcm: ByteArray, channels: Int, sampleRate: Int): ByteArray {
            val input = ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            val frames = input.remaining() / channels
            val wav = ByteBuffer.allocate(44 + frames * 2).order(ByteOrder.LITTLE_ENDIAN)
            wav.put("RIFF".toByteArray()).putInt(36 + frames * 2).put("WAVEfmt ".toByteArray())
                .putInt(16).putShort(1).putShort(1).putInt(sampleRate).putInt(sampleRate * 2)
                .putShort(2).putShort(16).put("data".toByteArray()).putInt(frames * 2)
            repeat(frames) {
                var sum = 0
                repeat(channels) { sum += input.get() }
                wav.putShort((sum / channels).toShort())
            }
            return wav.array()
        }

        const val DIR = "anki_media"
        const val DEFAULT_PADDING_MS = 250L

        /**
         * Cue range widened by [paddingMs] on both sides, clamped to the media.
         * When the media duration is unknown (0) the upper bound is unbounded.
         */
        fun clampedRange(
            startMs: Long,
            endMs: Long,
            durationMs: Long,
            paddingMs: Long = DEFAULT_PADDING_MS,
        ): LongRange {
            val start = (startMs.coerceAtLeast(0) - paddingMs).coerceAtLeast(0)
            val rawEnd = (if (endMs > startMs) endMs else startMs) + paddingMs
            val end = if (durationMs > 0) rawEnd.coerceAtMost(durationMs) else rawEnd
            return if (end > start) start..end else LongRange.EMPTY
        }
    }
}

