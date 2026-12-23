package com.maxer137.sudoku.data

import android.content.SharedPreferences
import android.os.SystemClock
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.maxer137.sudoku.core.Difficulty
import com.maxer137.sudoku.core.Game
import com.maxer137.sudoku.core.Settings
import com.maxer137.sudoku.core.StorageException
import com.maxer137.sudoku.core.Store
import com.maxer137.sudoku.core.openDirectory
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Lets the screens follow the current game and the settings, which the core keeps in [directory].
 *
 * Versions before there was a core used [oldPreferences] instead. It takes over what is in there
 * once, and leaves them as they are.
 */
class SudokuModel(directory: File, oldPreferences: List<SharedPreferences>) {
    private val store = Store(openDirectory(directory.path))
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    init {
        logFailure {
            store.importOld(oldPreferences.flatMap { it.all.entries }.associate { it.key to it.value.toString() })
        }
    }

    var game by mutableStateOf(store.game())
        private set

    var settings by mutableStateOf(store.settings())
        private set

    /** The difficulty of the puzzle that is being made, if any. */
    var generating by mutableStateOf<Difficulty?>(null)
        private set

    /** Replaces [game] by a new one, which can take a moment. Returns false if it's already busy doing so. */
    suspend fun startGame(difficulty: Difficulty): Boolean {
        if (generating != null) return false
        generating = difficulty
        // also finishes if the screen that wants it goes away
        scope.launch {
            val today = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())
            game = withContext(Dispatchers.Default) { store.newGame(difficulty, today) }
            generating = null
        }.join()
        return true
    }

    /** Stores [game] in the background. */
    fun saveGame() {
        scope.launch(Dispatchers.IO) { saveGameNow() }
    }

    /** Stores [game] before returning, for when the app may be closed any moment. */
    fun saveGameNow() = logFailure { store.saveGame(now()) }

    fun changeSettings(new: Settings) {
        settings = new
        scope.launch(Dispatchers.IO) { logFailure { store.saveSettings(new) } }
    }

    /** The game goes on if it can't be stored, for example because the device is full. */
    private fun logFailure(block: () -> Unit) {
        try {
            block()
        } catch (e: StorageException) {
            Log.e("Sudoku", "Storing or reading failed", e)
        }
    }
}

/** The clock that a [Game] uses. */
fun now(): Long = SystemClock.elapsedRealtime()
