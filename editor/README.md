# W1 reconstruction

This branch starts from the approved design at 89c5544 and restores the editor files from cab77d4. The previous 7bd021e checkout was unavailable. No original Mac or Android test result applies to these files.

From editor/ with Node 24, run `node test/interaction.test.mjs` and `node test/structure.test.mjs`. With Playwright available on the Node search path and CHROMIUM pointing at Chromium, run `node test/controls.cjs` for desktop and touch checks against simulated selections. See ../apps/android/w1/README.md for the isolated SDK host. The HTML template needs the editor bundle before it is runnable.
