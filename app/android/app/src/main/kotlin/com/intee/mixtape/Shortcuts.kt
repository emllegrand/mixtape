package com.intee.mixtape

import android.content.Context
import android.content.Intent
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * Direct share shortcuts: the collections show up in Android's share menu,
 * to add a reel in a single gesture.
 */
object Shortcuts {
    /** Must match res/xml/shortcuts.xml. */
    private const val CATEGORY = "com.intee.mixtape.category.SHARE_TARGET"
    const val EXTRA_SHORTCUT_ID = "android.intent.extra.shortcut.ID"
    private const val MAX = 4

    /**
     * Replaces the shortcuts with these collections, the first one ranked
     * highest. [removed]: the collections moved to the hidden side. A
     * "long-lived" shortcut can stay cached by Android after leaving the
     * list; for those, we also ask for it to be removed from the cache.
     */
    fun publish(context: Context, collections: List<Map<String, String>>, removed: List<String>) {
        val shortcuts = collections.take(MAX).mapIndexedNotNull { rank, collection ->
            val id = collection["id"] ?: return@mapIndexedNotNull null
            val name = collection["name"]?.takeIf { it.isNotBlank() } ?: return@mapIndexedNotNull null
            ShortcutInfoCompat.Builder(context, id)
                .setShortLabel(name)
                .setLongLabel(name)
                .setIcon(IconCompat.createWithResource(context, R.mipmap.ic_launcher))
                .setCategories(setOf(CATEGORY))
                .setIntent(Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN))
                .setLongLived(true)
                .setRank(rank)
                .build()
        }
        try {
            if (removed.isNotEmpty()) ShortcutManagerCompat.removeLongLivedShortcuts(context, removed)
            ShortcutManagerCompat.setDynamicShortcuts(context, shortcuts)
        } catch (e: RuntimeException) {
            // System rate limit or launcher without shortcuts: sharing in
            // two gestures is still available.
        }
    }
}
