package dev.rizurinn.hiyori.data.dictionary

/**
 * The dictionary artifacts hiyori installs on demand.
 *
 * v2.0 stopped packaging the generated blobs in the APK: the two files produced by
 * `tools/build_dictionary_assets.py` are installed into `noBackupFilesDir/dictionary`, either
 * from a download or from a copy a local (dev) build still packages under `assets/dictionary/`.
 */
enum class DictionaryArtifact(
    val fileName: String,
    val minBytes: Long,
    val packagedAsset: String,
) {
    DATABASE(
        fileName = "jmdict.sqlite",
        minBytes = DictionaryInstaller.MIN_DATABASE_BYTES,
        packagedAsset = "dictionary/jmdict-eng.sqlite.gz",
    ),
    LEXICON(
        fileName = "jmdict.lexicon",
        minBytes = DictionaryInstaller.MIN_LEXICON_BYTES,
        packagedAsset = "dictionary/jmdict-eng.lexicon",
    ),
    ;

    /** Assets are packaged gzipped, downloads may arrive either way. */
    val gzipped: Boolean get() = packagedAsset.endsWith(".gz")
}
