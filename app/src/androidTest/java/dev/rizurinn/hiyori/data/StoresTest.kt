package dev.rizurinn.hiyori.data

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.rizurinn.hiyori.data.backup.HiyoriBackup
import dev.rizurinn.hiyori.data.vocabulary.LearningState.KNOWN
import dev.rizurinn.hiyori.data.vocabulary.LearningState.LEARNING
import dev.rizurinn.hiyori.data.vocabulary.LearningState.NEW
import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord
import dev.rizurinn.hiyori.data.vocabulary.VocabularyStore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate

/** The parts that write the learner's data, against real SQLite. Nothing here touches the app's own files. */
@RunWith(AndroidJUnit4::class)
class StoresTest {
    private val base = InstrumentationRegistry.getInstrumentation().targetContext
    private val phones = ArrayList<Phone>()

    /** A separate, empty phone. */
    private inner class Phone(name: String) {
        val root = File(base.cacheDir, "stores-test/$name").apply { deleteRecursively(); mkdirs() }
        private val context: Context = object : ContextWrapper(base) {
            override fun getNoBackupFilesDir() = File(root, "no_backup").apply { mkdirs() }
            override fun getSharedPreferences(file: String, mode: Int): SharedPreferences =
                base.getSharedPreferences("stores-test-$name", mode)
        }
        init {
            context.getSharedPreferences("", 0).edit().clear().commit()
            phones += this
        }
        val store = LocalStore(context)
        val vocabulary = VocabularyStore(context)
        val ai = AiCacheDb.open(context)
        val subtitles = File(root, "subtitles").apply { mkdirs() }
        val backup = HiyoriBackup(store, vocabulary, ai, subtitles)

        fun state(word: String) = vocabulary.list().first { it.expression == word }.learningState
        fun close() {
            vocabulary.close()
            ai.close()
            root.deleteRecursively()
            context.getSharedPreferences("", 0).edit().clear().commit()
        }
    }

    @After
    fun close() = phones.forEach(Phone::close)

    private fun word(expression: String, translation: String = "", state: Int = NEW) =
        VocabularyRecord(expression = expression, sentence = "$expression。", aiTranslation = translation, learningState = state)

    @Test
    fun savingAWordAgainKeepsWhatItAlreadyHas() {
        val phone = Phone("a")
        val id = phone.vocabulary.upsert(word("食べる", "makan")).id
        phone.vocabulary.setState(id, KNOWN)
        phone.vocabulary.upsert(word("食べる"))
        val card = phone.vocabulary.list().single()
        assertEquals("makan", card.aiTranslation)
        assertEquals(KNOWN, card.learningState)
        phone.vocabulary.upsert(word("食べる", "menyantap"))
        assertEquals("menyantap", phone.vocabulary.list().single().aiTranslation)
    }

    @Test
    fun reviewsRaiseAndLapseOnlyTheWordsTheyName() {
        val phone = Phone("a")
        listOf("食べる", "水", "魚").forEach { phone.vocabulary.upsert(word(it)) }
        assertEquals(2, phone.vocabulary.applyReviews(mapOf("食べる" to KNOWN, "水" to LEARNING, "空" to KNOWN)))
        assertEquals(listOf(KNOWN, LEARNING, NEW), listOf("食べる", "水", "魚").map(phone::state))
        assertEquals("nothing new", 0, phone.vocabulary.applyReviews(mapOf("食べる" to KNOWN, "水" to LEARNING)))
        assertEquals(1, phone.vocabulary.applyReviews(mapOf("食べる" to LEARNING)))
        assertEquals(LEARNING, phone.state("食べる"))
    }

    @Test
    fun aBackupComesBackWholeAndRestoringTwiceChangesNothing() {
        val old = Phone("old")
        old.vocabulary.upsert(word("食べる", "makan", KNOWN))
        old.vocabulary.upsert(word("水", state = LEARNING))
        val day = LocalDate.of(2026, 12, 26)
        old.vocabulary.addActivity(day, 60_000, 10)
        old.vocabulary.addActivity(day, 30_000, 5)
        old.ai.put("k", AiExplanation("arti", "nuansa", listOf("poin")))
        old.store.saveThemeMode("dark")
        File(old.subtitles, "a_01.srt").writeText("isi")
        val zip = ByteArrayOutputStream().also { old.backup.write(it, includeKeys = false) }.toByteArray()

        val new = Phone("new")
        new.vocabulary.upsert(word("水", "air", KNOWN))
        new.vocabulary.addActivity(day, 10_000, 99)
        assertEquals(1, new.backup.restore { zip.inputStream() }.cards)
        repeat(2) {
            assertEquals(setOf("食べる", "水"), new.vocabulary.list().map { it.expression }.toSet())
            assertEquals("a card already here wins", KNOWN, new.state("水"))
            assertEquals("makan", new.vocabulary.list().first { it.expression == "食べる" }.aiTranslation)
            assertEquals(listOf(ActivityDay(day, 90_000, 99)), new.vocabulary.activity())
            assertEquals(listOf("poin"), new.ai.get("k")?.grammar)
            assertEquals("dark", new.store.loadThemeMode())
            assertEquals("isi", File(new.subtitles, "a_01.srt").readText())
            assertEquals(0, new.backup.restore { zip.inputStream() }.cards)
        }

        val broken = Phone("broken")
        assertTrue(runCatching { broken.backup.restore { zip.copyOf(zip.size / 2).inputStream() } }.isFailure)
        assertEquals("nothing half restored", 0, broken.vocabulary.count())
    }
}
