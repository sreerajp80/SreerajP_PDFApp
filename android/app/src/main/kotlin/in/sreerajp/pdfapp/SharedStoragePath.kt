package `in`.sreerajp.pdfapp

/**
 * Turns the raw path of an open file into its usual shared-storage form, or null.
 *
 * Android shows the same file under different mount points depending on the version
 * and on which process opened it (for example `/mnt/runtime/write/emulated/0/...` on
 * Android 10, or `/mnt/user/0/emulated/0/...` with FUSE on Android 11+). We map them all
 * to the `/storage/...` form the user sees, so two opens of the same file compare equal.
 *
 * Anything that is not shared storage (a pipe, a socket, the app's own private folders)
 * gives null: it is not a place the user could open the file from again.
 */
internal fun normalizeSharedStoragePath(raw: String?): String? {
    if (raw.isNullOrBlank() || !raw.startsWith("/")) return null
    // Mount views of the internal shared storage ("emulated") -> /storage/emulated/...
    val emulatedPrefixes = listOf(
        Regex("^/storage/emulated/"),
        Regex("^/mnt/runtime/[a-z_]+/emulated/"),
        Regex("^/mnt/user/\\d+/emulated/"),
        Regex("^/mnt/pass_through/\\d+/emulated/"),
        Regex("^/mnt/installer/\\d+/emulated/"),
        Regex("^/mnt/androidwritable/\\d+/emulated/"),
    )
    for (prefix in emulatedPrefixes) {
        val match = prefix.find(raw) ?: continue
        return "/storage/emulated/" + raw.substring(match.range.last + 1)
    }
    // The lower file system behind the emulated storage: /data/media/<user>/...
    Regex("^/data/media/(\\d+)/").find(raw)?.let { m ->
        return "/storage/emulated/${m.groupValues[1]}/" + raw.substring(m.range.last + 1)
    }
    // SD cards and USB drives: /storage/XXXX-XXXX/... or /mnt/media_rw/XXXX-XXXX/...
    Regex("^/(?:storage|mnt/media_rw|mnt/user/\\d+|mnt/runtime/[a-z_]+)/([0-9A-Fa-f]{4}-[0-9A-Fa-f]{4})/")
        .find(raw)?.let { m ->
            return "/storage/${m.groupValues[1]}/" + raw.substring(m.range.last + 1)
        }
    return null
}
