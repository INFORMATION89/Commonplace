package org.commonplace.android

import java.io.File
import java.time.ZonedDateTime

/** Compiled only into A1. NoteStore stages this sample library once, before opening the vault. */
class PreviewApp : CommonplaceApp() {
    override val starter: (File) -> Unit = { folder ->
        val now = ZonedDateTime.now()
        fun note(name: String, daysAgo: Long, body: String) {
            val file = File(folder, "$name.md")
            file.parentFile!!.mkdirs()
            file.writeText(body)
            check(file.setLastModified(now.minusDays(daysAgo).toInstant().toEpochMilli()))
        }

        // A snapshot with two existing pins. The app has no pin or unpin action.
        val pins = File(folder, ".commonplace/pins.txt")
        pins.parentFile!!.mkdirs()
        assets.open("pins.txt").use { input -> pins.outputStream().use { input.copyTo(it) } }
        val ids = pins.readLines()
        note("Weekend ideas", 8, "---\nid: ${ids[0]}\n---\nVisit the print studio by the river")
        note("Reading list", 4, "---\nid: ${ids[1]}\n---\nStart with the essays on urban gardens")

        note("Market morning", 0, "Pears, sourdough and a bunch of mint")
        note("Studio visit", 0, "Meet at the blue doors at noon\nBring the camera charger.")
        note("Train tickets", 1, "Window seat on the coast side\nPack a USB charger.")
        note("Balcony garden", 1, "Move the basil into the sun")
        note("Camera bag", 2, "Spare batteries and a lens cloth\nReplace the old charger.")
        note("Workshop", 3, "Print six copies of the agenda\nCheck the laptop charger.")
        note("Cycling route", 4, "Follow the canal to the old mill\nTake the bike light charger.")
        note("Desk drawer", 5, "Label the spare cables\nKeep a charger here.")
        note("Cabin keys", 6, "Collect the map from reception\nBorrow a charger.")
        note("Day hike", 7, "Leave before the heat\nFind the watch charger.")
        note("Sound check", 8, "Test the recorder in the hall\nBring its charger.")
        note("Night train", 9, "Pack a sweater and earplugs\nKeep the charger handy.")
        note("Family/Trip", 10, "Packing list\n\nPicnic blanket and the camera charger.")
        note("Work/Trip", 11, "Packing list\n\nConference badge and the laptop charger.")
        note("Field kit", 12, "Notebook and soft pencils\nCheck the portable charger.")
        note("Spare room", 13, "Fresh towels on the shelf\nLeave a phone charger.")
        note("Packing cubes", 14, "Use the green pouch for cables\nPut the charger on top.")
        note("Return borrowed gear", 16, "Blue tripod and the fast charger")
        note("Library desk", 18, "Ask about the missing charger")
        note("Repair shop", 23, "Test the charger before leaving")
        note("Museum day", 27, "Book the morning tour\nCharge the phone and pack the charger.")
        note("Long flight", 32, "Offline maps and a travel charger")
        note("Moving boxes", 40, "The spare charger is in box six")
        note("Spring plans", 67, "Take the ferry to the island")
    }
}
