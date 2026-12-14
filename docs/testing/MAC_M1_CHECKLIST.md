# Mac app, first test build

Use made-up text only. Nothing below is marked as passed. Tick a step when it
works; write down what happened when it does not.

1. [ ] On the CI run page, download **Commonplace-mac-test-build**. Double-click the
   download, then the `Commonplace.zip` inside it, and move **Commonplace** to
   Applications.
2. [ ] Open it. macOS will refuse the first time. Go to **System Settings → Privacy &
   Security**, scroll down, choose **Open Anyway**, then open it again.
3. [ ] Press **⌘N**, type a few lines, wait a moment. The window shows **Saved**.
4. [ ] Press **⌘Q**, open the app again and choose the note. Your text is there.
5. [ ] Choose **Note → Rename…** (⇧⌘R) and give it a name. Make a second note and try
   to give it the same name: you are told it is taken and both notes are unchanged.
6. [ ] Press **⌘⌫** and confirm. The note leaves the list. (While typing, ⌘⌫ also asks
   to delete the note; it does not delete a line.)
7. [ ] Open Recently Deleted (⇧⌘D). Restore the note, delete it again, then delete it
   permanently.
8. [ ] In Finder, choose **Go → Go to Folder** and enter
   `~/Library/Application Support/Commonplace/Library`. Open a note in TextEdit,
   change it, save, and go back to Commonplace: the change shows.
9. [ ] Do the create, rename and delete steps with the keyboard only.
10. [ ] Turn on VoiceOver (**⌘F5**). The buttons, the list and the editor are read out
    by name.
11. [ ] Switch to Dark mode in **System Settings → Appearance**. Everything is readable.
12. [ ] Type quotes and `---`. Note whether macOS changes them into curly quotes or long
    dashes.
