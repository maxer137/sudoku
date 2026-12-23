package com.maxer137.sudoku

import android.app.Application
import com.maxer137.sudoku.data.SudokuModel

class SudokuApplication : Application() {
    /** There is only one, so that a recreated activity continues with the same game. */
    val model by lazy {
        SudokuModel(filesDir, oldPreferences = listOf("game", "settings").map { getSharedPreferences(it, MODE_PRIVATE) })
    }
}
