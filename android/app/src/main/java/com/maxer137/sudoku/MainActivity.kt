package com.maxer137.sudoku

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Scaffold
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.maxer137.sudoku.ui.MainMenu
import com.maxer137.sudoku.ui.SudokuScreen
import com.maxer137.sudoku.ui.theme.SudokuTheme
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val model = (application as SudokuApplication).model
        setContent {
            var inGame by rememberSaveable { mutableStateOf(model.game?.view()?.isSolved == false) }
            val scope = rememberCoroutineScope()
            SudokuTheme {
                Scaffold(modifier = Modifier.fillMaxSize()) { innerPadding ->
                    val current = model.game
                    if (inGame && current != null) {
                        BackHandler { inGame = false }
                        key(current) {
                            SudokuScreen(
                                game = current,
                                modifier = Modifier.padding(innerPadding),
                                onSave = model::saveGame,
                                onSaveNow = model::saveGameNow,
                                onExit = { inGame = false },
                                settings = model.settings,
                                onSettingsChange = model::changeSettings,
                            )
                        }
                    } else {
                        MainMenu(
                            onStart = { difficulty ->
                                scope.launch {
                                    if (model.startGame(difficulty)) inGame = true
                                }
                            },
                            modifier = Modifier.padding(innerPadding),
                            generating = model.generating,
                            continueDifficulty = current?.takeUnless { it.view().isSolved }?.difficulty(),
                            onContinue = { inGame = true },
                        )
                    }
                }
            }
        }
    }
}
