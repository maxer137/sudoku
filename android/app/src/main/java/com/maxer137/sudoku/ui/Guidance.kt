package com.maxer137.sudoku.ui

import com.maxer137.sudoku.core.GuidanceStep
import com.maxer137.sudoku.core.House
import com.maxer137.sudoku.core.HouseKind
import com.maxer137.sudoku.core.Message
import com.maxer137.sudoku.core.Place
import com.maxer137.sudoku.core.Technique

/** Kept to a few words, leaving it to the highlighted cells to say where. */
val GuidanceStep.text: String
    get() = when (val message = message) {
        is Message.Use -> message.technique.title
        Message.LookHere -> "Look here"
        is Message.WhereDoesItGo -> "Where does the ${message.digit} go?"
        is Message.WhereCanItGo -> "Where can the ${message.digit} go?"
        Message.WhereCanItNotGo -> "So where can't it go here?"
        Message.WhatFitsHere -> "What fits here?"
        Message.WhatFitsTheseTwo -> "What fits these two?"
        Message.NoHint -> "No hint available"
        Message.FixMistakeFirst -> "Fix a mistake first"
        Message.NoMistakes -> "No mistakes so far"
        Message.CannotCheck -> "Can't check this board"
        Message.HasMistake -> "There's a mistake"
        is Message.Repeated -> "More than one ${message.digit} here"
        is Message.NoPlace ->
            if (message.isVisible) "No place for a ${message.digit} here"
            else "A ${message.digit} will run out of room here"
        is Message.NothingFits -> if (message.isVisible) "Nothing fits here" else "Soon nothing will fit here"
        Message.MistakeInThisBox -> "It's in this box"
        Message.ThisIsWrong -> "This one is wrong"
    }

/** Where to look, for those who can't see what is highlighted. */
val GuidanceStep.location: String?
    get() = areas.joinToString(" and ") { it.place.label }.ifEmpty { null }

val Technique.title: String
    get() = when (this) {
        Technique.HIDDEN_SINGLE -> "Hidden single"
        Technique.NAKED_SINGLE -> "Naked single"
        Technique.LOCKED_CANDIDATES -> "Locked candidates"
        Technique.NAKED_PAIR -> "Naked pair"
        Technique.X_WING -> "X-wing"
    }

val Technique.explanation: String
    get() = when (this) {
        Technique.HIDDEN_SINGLE -> "A digit has only one spot left in a row, column or box."
        Technique.NAKED_SINGLE -> "A cell has only one digit left that fits."
        Technique.LOCKED_CANDIDATES ->
            "A digit's only spots in a box are in one line, so it can't be elsewhere in that line. Or the other way around."
        Technique.NAKED_PAIR ->
            "Two cells in a row, column or box fit only the same two digits, so no other cell there can have them."
        Technique.X_WING ->
            "A digit's only two spots in each of two rows line up, so it can't be elsewhere in those columns. Or the other way around."
    }

private val Place.label: String
    get() = when (this) {
        is Place.House -> house.label
        is Place.Cell -> "row ${pos.row + 1} column ${pos.col + 1}"
    }

private val House.label: String
    get() = when (kind) {
        HouseKind.ROW -> "row ${index + 1}"
        HouseKind.COLUMN -> "column ${index + 1}"
        HouseKind.BOX -> "the ${BoxNames[index]} box"
    }

private val BoxNames = listOf(
    "top left", "top middle", "top right",
    "middle left", "center", "middle right",
    "bottom left", "bottom middle", "bottom right",
)
