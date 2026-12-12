const width = 12;
const segmenter = typeof Intl.Segmenter === "function"
  ? new Intl.Segmenter(undefined, { granularity: "grapheme" })
  : null;

function messagePages(text) {
  const pages = [];
  for (const line of text.split(/\r\n?|\n/)) {
    const message = line.trim().toUpperCase();
    if (!message) continue;
    const letters = segmenter
      ? Array.from(segmenter.segment(message), part => part.segment)
      : Array.from(message);
    for (let offset = 0; offset < letters.length; offset += width) {
      const page = letters.slice(offset, offset + width);
      const left = Math.floor((width - page.length) / 2);
      pages.push([...Array(left).fill(" "), ...page, ...Array(width - left - page.length).fill(" ")]);
    }
  }
  return pages.length ? pages : [Array(width).fill(" ")];
}

function drawBoard(board, letters, animate) {
  const flaps = letters.map(letter => {
    const flap = document.createElement("span");
    flap.className = animate ? "flap is-flipping" : "flap";
    const inner = document.createElement("span");
    inner.textContent = letter;
    flap.append(inner);
    return flap;
  });
  board.setAttribute("role", "img");
  board.setAttribute("aria-label", letters.join("").trim() || "Blank board");
  board.replaceChildren(...flaps);
}

function initPreview() {
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  for (const board of document.querySelectorAll("[data-board]")) {
    drawBoard(board, Array.from(board.dataset.board), !reduced.matches);
  }

  const input = document.querySelector("#preview-messages");
  const theme = document.querySelector("#preview-theme");
  const board = document.querySelector("#preview-board");
  const next = document.querySelector("#next");
  const count = document.querySelector("#page-count");
  let index = 0;

  function update(animate = false) {
    const pages = messagePages(input.value);
    index %= pages.length;
    board.dataset.theme = theme.value;
    drawBoard(board, pages[index], animate && !reduced.matches);
    count.textContent = `Page ${index + 1} of ${pages.length}`;
    if (animate) count.setAttribute("aria-label", count.textContent + ", " + pages[index].join("").trim());
    else count.removeAttribute("aria-label");
    next.disabled = pages.length === 1;
  }

  input.addEventListener("input", () => {
    index = 0;
    update();
  });
  theme.addEventListener("change", () => update());
  next.addEventListener("click", () => {
    index++;
    update(true);
  });
  update();
  document.querySelector(".settings-window").hidden = false;
}

if (typeof document !== "undefined") initPreview();
if (typeof module !== "undefined") module.exports = { messagePages };
