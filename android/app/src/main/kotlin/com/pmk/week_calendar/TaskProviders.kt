package com.pmk.week_calendar

import android.accounts.Account
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Bundle

/**
 * Task apps that DAVx5 syncs CalDAV tasks (VTODO) into and that expose the
 * OpenTasks contract (dmfs TaskContract). jtx Board uses its own schema and is
 * not supported here.
 */
object TaskProviders {
    data class Provider(
        val authority: String,
        val readPermission: String,
        val writePermission: String,
    )

    val all = listOf(
        // Tasks.org: applicationId "org.tasks", authority "$applicationId.opentasks".
        Provider(
            authority = "org.tasks.opentasks",
            readPermission = "org.tasks.permission.READ_TASKS",
            writePermission = "org.tasks.permission.WRITE_TASKS",
        ),
        Provider(
            authority = "org.dmfs.tasks",
            readPermission = "org.dmfs.permission.READ_TASKS",
            writePermission = "org.dmfs.permission.WRITE_TASKS",
        ),
    )

    private const val statusCompleted = 2
    private const val statusCancelled = 3

    fun installed(context: Context): List<Provider> = all.filter {
        context.packageManager.resolveContentProvider(it.authority, 0) != null
    }

    private fun tasksUri(authority: String): Uri = Uri.parse("content://$authority/tasks")

    /** All non-deleted, non-cancelled tasks that have a due date. */
    fun queryTasks(context: Context, providers: List<Provider>): List<Map<String, Any?>> {
        val tasks = mutableListOf<Map<String, Any?>>()
        for (provider in providers) {
            context.contentResolver.query(
                tasksUri(provider.authority),
                arrayOf("_id", "title", "due", "is_allday", "status", "list_color"),
                "due IS NOT NULL AND _deleted = 0 AND (status IS NULL OR status != ?)",
                arrayOf(statusCancelled.toString()),
                "due ASC",
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val title = cursor.getString(1)?.trim().orEmpty()
                    if (title.isEmpty()) continue
                    tasks.add(
                        mapOf(
                            "id" to cursor.getLong(0).toString(),
                            "authority" to provider.authority,
                            "title" to title,
                            "dueMillis" to cursor.getLong(2),
                            "allDay" to (cursor.getInt(3) != 0),
                            "completed" to (!cursor.isNull(4) && cursor.getInt(4) == statusCompleted),
                            "color" to if (cursor.isNull(5)) null else cursor.getInt(5).toLong() and 0xffffffffL,
                        ),
                    )
                }
            }
        }
        return tasks
    }

    /**
     * Writes completion as a normal app (not as sync adapter), so the task is
     * marked dirty, then asks the account's sync adapter to upload it.
     */
    fun setCompleted(context: Context, authority: String, taskId: Long, completed: Boolean) {
        require(all.any { it.authority == authority }) { "Unsupported task provider." }
        val uri = ContentUris.withAppendedId(tasksUri(authority), taskId)
        val values = ContentValues().apply {
            if (completed) {
                put("status", statusCompleted)
                put("completed", System.currentTimeMillis())
            } else {
                put("status", 0)
                putNull("completed")
            }
        }
        if (context.contentResolver.update(uri, values, null, null) <= 0) {
            throw IllegalStateException("Task provider did not update the task.")
        }

        try {
            context.contentResolver.query(
                uri,
                arrayOf("account_name", "account_type"),
                null,
                null,
                null,
            )?.use { cursor ->
                if (!cursor.moveToFirst()) return
                val name = cursor.getString(0)
                val type = cursor.getString(1)
                if (name.isNullOrEmpty() || type.isNullOrEmpty()) return
                ContentResolver.requestSync(
                    Account(name, type),
                    authority,
                    Bundle().apply {
                        putBoolean(ContentResolver.SYNC_EXTRAS_UPLOAD, true)
                        putBoolean(ContentResolver.SYNC_EXTRAS_EXPEDITED, true)
                    },
                )
            }
        } catch (_: Exception) {
            // ponytail: best effort; the sync adapter uploads dirty tasks on its next run.
        }
    }
}
