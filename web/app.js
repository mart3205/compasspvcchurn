const accountNumberEl = document.getElementById("accountNumber");
const analyzeBtn = document.getElementById("analyzeBtn");
const statusEl = document.getElementById("status");
const loaderEl = document.getElementById("loader");
const analysisEl = document.getElementById("analysis");
const analysisContentEl = analysisEl.querySelector(".analysis-content"); // Get the content wrapper
const fieldsTableBody = document.getElementById("fieldsTable");

// Input validation function
function validateInput() {
  const value = accountNumberEl.value.trim();
  
  // Remove previous validation classes
  accountNumberEl.classList.remove("valid", "invalid");
  
  if (value === "") {
    // Empty input - neutral state
    analyzeBtn.disabled = true;
    return;
  }
  
  // Check if it's a valid integer
  const isValidInteger = /^\d+$/.test(value) && parseInt(value) > 0;
  
  if (isValidInteger) {
    accountNumberEl.classList.add("valid");
    analyzeBtn.disabled = false;
  } else {
    accountNumberEl.classList.add("invalid");
    analyzeBtn.disabled = true;
  }
}

// Initialize button state
analyzeBtn.disabled = true;

function setStatus(message, type) {
  statusEl.textContent = message;
  statusEl.classList.remove("hidden", "error", "ok");
  if (type === "error") statusEl.classList.add("error");
  if (type === "ok") statusEl.classList.add("ok");
}

function clearStatus() {
  statusEl.classList.add("hidden");
  statusEl.textContent = "";
  statusEl.classList.remove("error", "ok");
}

function showLoader(show) {
  loaderEl.classList.toggle("hidden", !show);
  analyzeBtn.disabled = show;
}

function escapeHtml(s) {
  return String(s ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
}

// Render bullets / headings nicely
// Render bullets / headings nicely (improved section headers)
function renderAnalysis(text) {
  const raw = (text || "").trim();
  if (!raw) {
    analysisEl.classList.add("empty");
    analysisContentEl.innerHTML = "No analysis available.";
    return;
  }

  analysisEl.classList.remove("empty");

  const lines = raw
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean);

  const html = [];
  let inList = false;

  const closeList = () => {
    if (inList) {
      html.push("</ul>");
      inList = false;
    }
  };

  // Headers we want to emphasize
  const HEADER_HINTS = [
    "client profile",
    "churn risk level",
    "churn risk explanation",
    "actions",
    "email draft",
  ];

  const normalize = (s) => (s || "").toLowerCase();

  // Detect lines like:
  // **Client Profile:** text...
  // Client Profile: text...
  // • **Client Profile:** text...
  function looksLikeSectionHeader(line) {
    const l = normalize(line)
      .replace(/^(\*|-|•)\s*/, "") // remove bullet prefix
      .replace(/\*\*/g, "") // remove ** markers
      .trim();

    const hasColon = l.includes(":");
    if (!hasColon) return false;

    const head = l.split(":")[0].trim();
    // Only treat as header if it matches one of our known sections
    return HEADER_HINTS.some((h) => head.includes(h));
  }

  function splitHeaderAndRest(line) {
    let s = (line || "").trim();
    s = s.replace(/^(\*|-|•)\s*/, ""); // remove bullet prefix
    s = s.replace(/\*\*/g, "") // remove ** markers

    const idx = s.indexOf(":");
    if (idx === -1) return [s.trim(), ""];
    const header = s.slice(0, idx).trim();
    const rest = s.slice(idx + 1).trim();
    return [header, rest];
  }

  for (const line of lines) {
    const isBullet =
      line.startsWith("*") || line.startsWith("-") || line.startsWith("•");

    // Section header handling
    if (looksLikeSectionHeader(line)) {
      closeList();
      const [header, rest] = splitHeaderAndRest(line);
      html.push(`<h3>${escapeHtml(header)}</h3>`);
      if (rest) html.push(`<div>${escapeHtml(rest)}</div>`);
      continue;
    }

    // Old-style heading: line is exactly **Heading**
    const isHeadingOnly = line.startsWith("**") && line.endsWith("**");
    if (isHeadingOnly) {
      closeList();
      html.push(`<h3>${escapeHtml(line.replaceAll("**", ""))}</h3>`);
      continue;
    }

    // Bullets
    if (isBullet) {
      if (!inList) {
        html.push("<ul>");
        inList = true;
      }
      html.push(`<li>${escapeHtml(line.replace(/^(\*|-|•)\s*/, ""))}</li>`);
    } else {
      closeList();
      html.push(`<div>${escapeHtml(line)}</div>`);
    }
  }

  closeList();
  analysisContentEl.innerHTML = html.join(""); // Use the content wrapper instead
}

function renderFieldsTable(fields) {
  const entries = Object.entries(fields || {});
  if (!entries.length) {
    fieldsTableBody.innerHTML = `<tr><td colspan="2" class="muted">No data</td></tr>`;
    return;
  }

  fieldsTableBody.innerHTML = entries
    .map(([k, v]) => {
      const value = escapeHtml(v).replaceAll("\\n", "<br/>");
      return `<tr><td class="key">${escapeHtml(k)}</td><td>${value}</td></tr>`;
    })
    .join("");
}

async function analyze() {
  clearStatus();
  const accountNumber = String(accountNumberEl.value || "").trim();

  if (!accountNumber) {
    setStatus("Please enter an account_number.", "error");
    return;
  }

  showLoader(true);

  try {
    const res = await fetch(
      `/api/analyze?account_number=${encodeURIComponent(accountNumber)}`
    );
    const data = await res.json();

    if (!res.ok) {
      throw new Error(data?.error || `HTTP ${res.status}`);
    }

    renderAnalysis(data.analysis);
    renderFieldsTable(data.fields);
    setStatus(`Analysis completed for account ${data.account_number}.`, "ok");
  } catch (err) {
    renderAnalysis("");
    renderFieldsTable({});
    setStatus(err.message || "Unexpected error", "error");
  } finally {
    showLoader(false);
  }
}

analyzeBtn.addEventListener("click", analyze);
accountNumberEl.addEventListener("keydown", (e) => {
  if (e.key === "Enter") analyze();
});

// Add input validation listeners
accountNumberEl.addEventListener("input", validateInput);
accountNumberEl.addEventListener("paste", () => {
  // Validate after paste event completes
  setTimeout(validateInput, 0);
});
