package dev.rizurinn.hiyori.data

data class VideoItem(
    val title: String,
    val subtitle: String,
    val language: StudyLanguage,
    val progress: Float,
    val cues: List<SubtitleCue>,
)

data class MiningCard(
    val expression: String,
    val reading: String,
    val meaning: String,
    val sentence: String,
    val language: StudyLanguage,
    val sourceTitle: String,
    val timestampMs: Long,
)

object DemoLibrary {
    val japaneseCues = listOf(
        SubtitleCue(1, 0, 2_600, "今日の天気はいいですね。"),
        SubtitleCue(2, 2_700, 5_500, "一緒に日本語を勉強しましょう。"),
        SubtitleCue(3, 5_600, 8_800, "字幕をタップして言葉を調べます。"),
    )
    val mandarinCues = listOf(
        SubtitleCue(1, 0, 2_400, "今天天气很好。"),
        SubtitleCue(2, 2_500, 5_300, "我们一起学习中文。"),
        SubtitleCue(3, 5_400, 8_700, "点击字幕里的词语查看意思。"),
    )

    val videos = listOf(
        VideoItem(
            title = "Japanese Daily Scene",
            subtitle = "Local sample · SRT ready · 3 lines",
            language = StudyLanguage.JAPANESE,
            progress = 0.38f,
            cues = japaneseCues,
        ),
        VideoItem(
            title = "Mandarin Conversation",
            subtitle = "Local sample · CC-CEDICT path planned",
            language = StudyLanguage.MANDARIN,
            progress = 0.22f,
            cues = mandarinCues,
        ),
    )
}
