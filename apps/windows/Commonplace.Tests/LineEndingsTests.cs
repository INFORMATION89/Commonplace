using Commonplace.Notes;

namespace Commonplace.Tests;

[TestClass]
public class LineEndingsTests
{
    [TestMethod]
    [DataRow("a\r\nb\r\nc\r\n")]
    [DataRow("a\nb\r\nc\rd")]
    [DataRow("")]
    public void UnchangedTextKeepsItsExactBytes(string original)
    {
        Assert.AreEqual(original, LineEndings.ForFile(original, LineEndings.ForEditor(original)));
    }

    [TestMethod]
    [DataRow("a\r\nb\r\n", "a\rbee\r", "a\r\nbee\r\n")]
    [DataRow("a\nb\n", "a\rb\rc\r", "a\nb\nc\n")]
    [DataRow("a\r\nb\nc\r\nd", "a\rb\rcc\rd", "a\r\nb\ncc\r\nd")]
    [DataRow("", "one\rtwo", "one\ntwo")]
    [DataRow("x\r\ny", "x\r\ry", "x\r\n\r\ny")]
    [DataRow("a\r\nb", "ab", "ab")]
    [DataRow("a\rX\nb\r\nc\nd", "a\r\rb\rc\rd", "a\r\r\nb\r\nc\nd")]
    public void OnlyTheEditedPartChanges(string original, string edited, string expected)
    {
        Assert.AreEqual(expected, LineEndings.ForFile(original, edited));
    }

    [TestMethod]
    public void TheSavedTextAlwaysShowsAsWhatWasTyped()
    {
        var random = new Random(1);
        const string alphabet = "ab\r\n";
        string Next() => new(Enumerable.Range(0, random.Next(10))
            .Select(_ => alphabet[random.Next(alphabet.Length)]).ToArray());

        for (var run = 0; run < 5000; run++)
        {
            var original = Next();
            var edited = LineEndings.ForEditor(Next());
            var saved = LineEndings.ForFile(original, edited);
            Assert.AreEqual(edited, LineEndings.ForEditor(saved), $"run {run}");
        }
    }
}
