package com.maxer137.sudoku.data

import android.content.Context
import android.content.SharedPreferences
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.maxer137.sudoku.core.Cell
import com.maxer137.sudoku.core.Difficulty
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Uses files and preferences of its own, so this leaves the game on the device alone. */
@RunWith(AndroidJUnit4::class)
class SudokuModelTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val directory = File(context.cacheDir, "test")
    private val preferences = listOf("test_game", "test_settings").map { context.getSharedPreferences(it, Context.MODE_PRIVATE) }
    private val today = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())

    private fun open() = SudokuModel(directory, preferences)

    private fun SharedPreferences.store(change: SharedPreferences.Editor.() -> Unit) =
        assertTrue(edit().apply(change).commit())

    /** What version 1.0 does. */
    private fun playOldVersion() {
        preferences[0].store {
            putString("difficulty", "MEDIUM")
            putString("seed", "2$today")
            putString("grid", "g5,f9,n137" + ",.".repeat(78))
            putLong("elapsed_ms", 83_500)
            putString("date", today)
            putInt("count_MEDIUM", 1)
        }
        preferences[1].store {
            putBoolean("show_timer", false)
            putBoolean("number_pad_on_left", true)
        }
    }

    @Before
    @After
    fun clear() {
        directory.deleteRecursively()
        preferences.forEach { it.store { clear() } }
    }

    @Test
    fun newInstallation_startsWithoutGame() {
        val model = open()
        assertNull(model.game)
        assertTrue(model.settings.showTimer)
        assertFalse(model.settings.numberPadOnLeft)
    }

    @Test
    fun update_keepsGameAndSettings() {
        playOldVersion()
        repeat(2) {
            val model = open()
            val game = model.game!!
            assertEquals(Difficulty.MEDIUM, game.difficulty())
            assertEquals(listOf(Cell.Given(5), Cell.Filled(9), Cell.Notes(listOf(1, 3, 7))), game.view().cells.take(3))
            assertEquals(83_500, game.elapsedMs(now()))
            assertFalse(model.settings.showTimer)
            assertTrue(model.settings.numberPadOnLeft)
            // from now on it has files of its own
            preferences.forEach { it.store { clear() } }
        }
    }

    @Test
    fun update_doesNotRepeatPuzzlesOfTheDay() = runBlocking {
        playOldVersion()
        val model = open()
        withContext(Dispatchers.Main) { assertTrue(model.startGame(Difficulty.MEDIUM)) }
        assertEquals("2${today}1", model.game!!.seed())
        assertEquals("2${today}1", open().game!!.seed())
    }
}
