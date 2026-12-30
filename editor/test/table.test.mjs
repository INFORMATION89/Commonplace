import test from "node:test";
import assert from "node:assert/strict";
import { parseTable, newTable, parseTabular, tableEdit } from "../src/table.mjs";

const source = "|a|b|\n|:-|-:|\n| one | two \\| three |\n|x|";
function edit(text, ...args) {
  const result = tableEdit(text, ...args);
  if (!result) return null;
  return result.changes.toSorted((a, b) => b.from - a.from).reduce((value, { from, to = from, insert = "" }) => value.slice(0, from) + insert + value.slice(to), text);
}
test("cells, alignment, escapes and short rows", () => {
  const table = parseTable(source);
  assert.deepEqual(table.align, ["left", "right"]);
  assert.equal(table.rows[1].cells[1].text, "two \\| three");
  assert.equal(parseTable("a\nb"), null);
});
test("a cell edit changes that cell only", () => {
  assert.equal(edit(source, "cell", 1, 0, "uno"), source.replace("one", "uno"));
  assert.equal(edit(source, "cell", 2, 1, "y"), source.replace("\n|x|", "\n| x | y |"));
});
test("rows and columns", () => {
  const small = "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |";
  for (const [action, row, column, expected] of [
    ["rowBelow", 1, 0, "| a | b |\n| --- | --- |\n| 1 | 2 |\n|  |  |\n| 3 | 4 |"],
    ["rowAbove", 0, 0, "| a | b |\n| --- | --- |\n|  |  |\n| 1 | 2 |\n| 3 | 4 |"],
    ["rowDown", 1, 0, "| a | b |\n| --- | --- |\n| 3 | 4 |\n| 1 | 2 |"],
    ["columnAfter", 0, 0, "| a |  | b |\n| --- | --- | --- |\n| 1 |  | 2 |\n| 3 |  | 4 |"],
    ["columnRight", 0, 0, "| b | a |\n| --- | --- |\n| 2 | 1 |\n| 4 | 3 |"],
    ["deleteRow", 2, 0, "| a | b |\n| --- | --- |\n| 1 | 2 |"],
    ["deleteColumn", 0, 1, "| a |\n| --- |\n| 1 |\n| 3 |"],
    ["alignCenter", 0, 1, "| a | b |\n| --- | :-: |\n| 1 | 2 |\n| 3 | 4 |"],
  ]) assert.equal(edit(small, action, row, column), expected, action);
  for (const [action, row, column] of [["rowUp", 1, 0], ["rowDown", 2, 0], ["deleteRow", 0, 0], ["columnLeft", 0, 0]]) assert.equal(tableEdit(small, action, row, column), null, action);
});
test("duplicating, clearing and making a header", () => {
  const small = "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 3 | 4 |";
  assert.equal(edit(small, "duplicateRow", 1, 0), "| a | b |\n| --- | --- |\n| 1 | 2 |\n| 1 | 2 |\n| 3 | 4 |");
  // A header's copy starts the body.
  assert.equal(edit(small, "duplicateRow", 0, 0), "| a | b |\n| --- | --- |\n| a | b |\n| 1 | 2 |\n| 3 | 4 |");
  assert.equal(edit(small, "duplicateColumn", 0, 1), "| a | b | b |\n| --- | --- | --- |\n| 1 | 2 | 2 |\n| 3 | 4 | 4 |");
  assert.equal(edit(small, "clearRow", 1, 0), "| a | b |\n| --- | --- |\n| | |\n| 3 | 4 |");
  assert.equal(edit(small, "clearColumn", 0, 0), "| | b |\n| --- | --- |\n| | 2 |\n| | 4 |");
  assert.equal(edit(small, "headerRow", 2, 0), "| 3 | 4 |\n| --- | --- |\n| 1 | 2 |\n| a | b |");
  assert.equal(tableEdit(small, "headerRow", 0, 0), null);
  // The header and the last row stay.
  assert.equal(tableEdit("| a |\n| --- |\n| 1 |", "deleteRow", 1, 0), null);
  assert.notEqual(tableEdit(small, "deleteRow", 1, 0), null);
});
test("spreadsheet text", () => {
  assert.deepEqual(parseTabular("a\tb\r\n\"1\n2\"\t\"say \"\"hi\"\"\"\n"), [["a", "b"], ["1\n2", 'say "hi"']]);
  assert.equal(parseTabular("no tabs\nhere"), null);
  assert.equal(newTable(1, 2, [["a|b", "c"]]), "| a\\|b | c |\n| --- | --- |\n|  |  |");
  assert.equal(edit("| a | b |\n| - | - |\n| 1 | 2 |", "paste", 1, 1, [["x", "y"], ["z", "w"]]), "| a | b |  |\n| - | - | --- |\n| 1 | x | y |\n|  | z | w |");
});
