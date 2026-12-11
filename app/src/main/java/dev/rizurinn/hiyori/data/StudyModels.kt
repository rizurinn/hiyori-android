package dev.rizurinn.hiyori.data

data class MiningCard(
    val expression: String,
    val reading: String,
    val meaning: String,
    val sentence: String,
    val language: StudyLanguage,
    val sourceTitle: String,
    val timestampMs: Long,
)
