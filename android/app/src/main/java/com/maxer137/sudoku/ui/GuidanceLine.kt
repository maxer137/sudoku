package com.maxer137.sudoku.ui

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import com.maxer137.sudoku.R
import com.maxer137.sudoku.core.Guidance
import com.maxer137.sudoku.core.GuidanceStep
import com.maxer137.sudoku.core.Message
import com.maxer137.sudoku.core.Technique
import com.maxer137.sudoku.ui.theme.SudokuTheme

/** Shows the step of [guidance] at index [current]. */
@Composable
fun GuidanceLine(
    guidance: Guidance,
    current: Int,
    onNext: () -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    onSkip: (() -> Unit)? = null,
    onCheck: (() -> Unit)? = null,
) {
    var explained by remember(guidance) { mutableStateOf<Technique?>(null) }
    val step = guidance.steps[current]

    Surface(modifier.fillMaxWidth(), shape = CircleShape, color = MaterialTheme.colorScheme.secondaryContainer) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = step.text,
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.weight(1f, fill = false).semantics {
                        liveRegion = LiveRegionMode.Polite
                        contentDescription = listOfNotNull(step.text, step.location).joinToString(", ")
                    },
                )
                guidance.technique?.let { technique ->
                    IconButton(onClick = { explained = technique }) {
                        Icon(painterResource(R.drawable.ic_info), contentDescription = "About ${technique.title}")
                    }
                }
            }
            when {
                current < guidance.steps.lastIndex -> TextButton(onClick = onNext) { Text("Next") }
                guidance.canSkip && onSkip != null -> TextButton(onClick = onSkip) { Text("Skip") }
                guidance.suggestsCheck && onCheck != null -> TextButton(onClick = onCheck) { Text("Check") }
            }
            IconButton(onClick = onClose) {
                Icon(painterResource(R.drawable.ic_close), contentDescription = "Close")
            }
        }
    }

    explained?.let { technique ->
        AlertDialog(
            onDismissRequest = { explained = null },
            title = { Text(technique.title) },
            text = { Text(technique.explanation) },
            confirmButton = { TextButton(onClick = { explained = null }) { Text("OK") } },
        )
    }
}

@Preview(showBackground = true, widthDp = 380)
@Composable
private fun GuidanceLinePreview() {
    val steps = listOf(Message.HasMistake, Message.MistakeInThisBox).map { GuidanceStep(it, areas = emptyList()) }
    val guidance = Guidance(steps, technique = null, canSkip = false, suggestsCheck = false)
    SudokuTheme { GuidanceLine(guidance, current = 0, onNext = {}, onClose = {}) }
}
