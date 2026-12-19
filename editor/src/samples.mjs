// Invented practice notes and placeholder files. Nothing here is loaded from
// or saved to the computer.
const bytes = text => new TextEncoder().encode(text);
const chart = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 960 420" role="img"><rect width="960" height="420" fill="#dfe6e4"/><path d="M0 250Q120 150 240 250T480 250T720 250T960 250V420H0Z" fill="#7fa39b"/><path d="M0 300Q120 220 240 300T480 300T720 300T960 300V420H0Z" fill="#3f6b63"/><g stroke="#26423d" stroke-width="2">${Array.from({ length: 13 }, (_, i) => `<path d="M${i * 80} 20v${i % 3 ? 10 : 20}"/>`).join("")}</g></svg>`;
const table = "Time,Height\n06:12,0.4 m\n12:25,3.1 m\n18:40,0.6 m\n";
export const sampleFiles = [
  { source: "assets/tide-chart.svg", type: "image/svg+xml", bytes: bytes(chart), image: true },
  { source: "assets/tide-table.csv", type: "text/csv", bytes: bytes(table), image: false },
];

const shore = `The morning ferry slipped out before the fog lifted. By the time I reached the pier, only a **thin line of white** marked its path.

> The tide keeps a different clock.

## A walk along the shore

- Follow the old railway path
- Find the steps down to the beach
- Take a pencil and a small notebook

The first word I wrote was *stillness*. Then the gulls arrived.

## Field notes

At low tide, a whole second landscape appears. The rocks are slick and dark, the pools bright as little mirrors.

Try a new line below. Type / for commands or select a few words to format them.

`;
const everything = `This note uses every supported kind of formatting. Change anything. It resets when you quit.

## Words

Text can be **bold**, *italic*, ~~crossed out~~ or \`code\`, and styles can ***combine***. Links look like [the tide tables](https://example.com/tides "Example"), and addresses such as https://example.com become links by themselves.

Characters such as \\*these\\* stay exactly as written. ¿Dónde está el café más cercano? El niño comió una piña.

### A third level

#### A fourth level

##### A fifth level

###### A sixth level

## Lists

- Coast
  - Harbor
    - North pier
  - Lighthouse
- Hills

1. Pack the bag
2. Check the weather
3. Leave before eight

- [x] Charge the lamp
- [ ] Copy the tide times
- [ ] Return the library book

## Quotes and dividers

> The sea does not reward those who are too anxious.
> It waits.

---

## Table

| Place | High tide | Notes |
| :-- | --: | :-: |
| Harbor | 06:12 | **Busy** early |
| North pier | 06:20 | Quiet |
| Lighthouse | 06:31 | Bring a lamp |

## Code

\`\`\`javascript
// Minutes until the next high tide
function untilHigh(now, next) {
  const minutes = Math.round((next - now) / 60000);
  return minutes > 0 ? \`\${minutes} min\` : "now";
}
\`\`\`

## Pictures and files

![Two lines of waves below a ruler](assets/tide-chart.svg "Tide heights for one day")

[Tide table](assets/tide-table.csv)

`;
const long = Array.from({ length: 400 }, (_, i) => `## Entry ${i + 1}\n\nOn day ${i + 1} the water stood **${(i * 37) % 290} cm** above the lowest mark. The wind came from the *${["north", "east", "south", "west"][i % 4]}* and the harbor was ${i % 3 ? "quiet" : "busy"} until noon.\n\n- Checked the mooring lines\n- Wrote to the [harbor office](https://example.com/${i + 1})\n\nNobody asked why the lighthouse keeper counted the boats twice. The second count was always the one he wrote down.\n`).join("\n");

export const notes = [
  { id: "shore", title: "At the water’s edge", text: shore },
  { id: "everything", title: "Everything in one note", text: everything },
  { id: "long", title: "A year at the harbor", text: long },
  { id: "blank", title: "", text: "" },
];
