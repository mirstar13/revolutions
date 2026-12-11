"use strict";

const byId = (id) => document.getElementById(id);
const report = JSON.parse(byId("campaign-data").textContent);
const { snapshot, events, digest } = report;
const names = (rows) => new Map(rows.map(({ id, name }) => [id, name]));
const locationNames = names(snapshot.locations);
const personNames = names(snapshot.people);
const factionNames = names(snapshot.organizations);
const institutionNames = names(snapshot.institutions);
const affiliations = (ids, lookup) => ids.map((id) => lookup.get(id) ?? `#${id}`).join(", ") || "—";
const label = (name) => name.replace(/([a-z])([A-Z])/g, "$1 $2");
const platforms = new Map((snapshot.faction_platforms ?? []).map(({ organization, positions }) => [organization, positions]));
const cooperative = snapshot.cooperative;
const showLifecycle = cooperative && cooperative.phase !== "Proposed";

function showPositions(positions) {
  return positions ? `Autonomy ${positions.local_autonomy} · Worker representation ${positions.worker_representation} · Services ${positions.public_services}` : "—";
}

function supportShares(support) {
  const shares = Object.entries(support.factions).map(([id, value]) => [factionNames.get(Number(id)), value]);
  shares.push(["Unaffiliated", support.neutral]);
  return shares.sort((a, b) => b[1] - a[1]).map(([name, value]) => `${name} ${value / 100}%`).join(" · ");
}

function historyRow(event) {
  const [kind, fields] = typeof event.kind === "string" ? [event.kind, {}] : Object.entries(event.kind)[0];
  let title = label(kind);
  if (kind === "CooperativeChanged") {
    title = fields.phase === "Dissolved" ? "Cooperative dissolved" : {
      Found: "Cooperative founded", Join: "Joined cooperative", Leave: "Left cooperative",
    }[fields.action];
  }
  return [
    event.tick,
    { title, detail: { id: event.id, ...fields, causes: event.causes, audience: event.audience } },
    locationNames.get(event.location),
    affiliations(event.participants, personNames),
    affiliations(event.institutions, institutionNames),
  ];
}

const views = {
  world: {
    title: "Locations",
    columns: ["Location", "Controller", "Welfare", "Condition", "Public support"],
    rows: snapshot.locations.map((place) => [
      place.name, factionNames.get(place.controller), `${place.welfare}/100`, `${place.condition}/100`, supportShares(place.support),
    ]),
  },
  characters: {
    title: "Characters",
    columns: ["Name", "Location", "Employment", "Scheduled activity", "Memberships", "Profile"],
    rows: snapshot.people.map((person) => [
      person.name,
      locationNames.get(person.location),
      institutionNames.get(person.employment) ?? "—",
      person.scheduled_activity ? label(person.scheduled_activity) : "—",
      affiliations(person.memberships, factionNames),
      person.profile ? {
        title: `Fabrication ${person.profile.fabrication}/100`,
        detail: `Civic engagement ${person.profile.civic_engagement}/100\n${showPositions(person.profile.beliefs)}`,
      } : "—",
    ]),
  },
  factions: {
    title: "Factions",
    columns: ["Faction", "Members", "Public platform", ...(showLifecycle ? ["Status"] : [])],
    rows: snapshot.organizations.map((faction) => [
      faction.name,
      snapshot.people.filter((person) => person.memberships.includes(faction.id)).length,
      showPositions(platforms.get(faction.id)),
      ...(showLifecycle ? [faction.id === cooperative.organization ? cooperative.phase : "Active"] : []),
    ]),
  },
  institutions: {
    title: "Institutions",
    columns: ["Institution", "Type", "Location", "Operator", "Officer", "Stock"],
    rows: snapshot.institutions.map((institution) => [
      institution.name, label(institution.kind), locationNames.get(institution.location),
      factionNames.get(institution.operator), personNames.get(institution.officer), institution.stock,
    ]),
  },
  history: {
    title: "History",
    columns: ["Day", "Event", "Location", "People", "Institutions"],
    rows: events.map(historyRow).reverse(),
  },
};

if (snapshot.lending_office) {
  const office = snapshot.lending_office;
  views.offices = {
    title: "Offices",
    columns: ["Office", "Organization", "Holder", "Deputy", "Term ends", "Lending access"],
    rows: [[
      "Quarter lending office",
      factionNames.get(office.organization),
      office.holder_name ?? "Vacant",
      office.deputy_name ?? "—",
      office.ends == null ? "—" : `Day ${office.ends}`,
      office.public_lending ? "Visitors welcome" : "Residents only",
    ]],
  };
  byId("views").querySelector('[href="#offices"]').hidden = false;
}

if (snapshot.inventory) {
  const containerNames = names(snapshot.inventory.containers);
  views.inventory = {
    title: "Inventory",
    columns: ["Item", "Custody", "Container or carrier"],
    rows: snapshot.inventory.developer_items.map((item) => {
      const [[place, id]] = Object.entries(item.place);
      return [item.name, place, (place === "Stored" ? containerNames : personNames).get(id) ?? `#${id}`];
    }),
  };
  byId("views").querySelector('[href="#inventory"]').hidden = false;
}

const search = byId("search");
const navigation = Array.from(byId("views").querySelectorAll("a"));
const pageSize = 50;
let activeView;
let page = 0;
let matchingRows = [];

function findRows() {
  const term = search.value.trim().toLocaleLowerCase();
  matchingRows = term ? activeView.rows.filter((row) => row.some((value) => {
    const text = typeof value === "object" ? `${value.title} ${JSON.stringify(value.detail)}` : String(value);
    return text.toLocaleLowerCase().includes(term);
  })) : activeView.rows;
  page = 0;
  drawRows();
}

function cellValue(cell, value) {
  if (typeof value !== "object") {
    cell.textContent = value ?? "—";
    return;
  }
  const details = document.createElement("details");
  const summary = document.createElement("summary");
  summary.textContent = value.title;
  const content = document.createElement("pre");
  content.className = "detail";
  content.textContent = typeof value.detail === "string" ? value.detail : JSON.stringify(value.detail, null, 2);
  details.append(summary, content);
  cell.append(details);
}

function drawRows() {
  const body = byId("records");
  body.replaceChildren();
  const start = page * pageSize;
  for (const row of matchingRows.slice(start, start + pageSize)) {
    const output = body.insertRow();
    row.forEach((value, index) => {
      const cell = output.insertCell();
      cell.dataset.label = activeView.columns[index];
      cellValue(cell, value);
    });
  }
  if (!matchingRows.length) {
    const empty = body.insertRow().insertCell();
    empty.colSpan = activeView.columns.length;
    empty.textContent = "No matching records.";
  }
  const pages = Math.ceil(matchingRows.length / pageSize);
  byId("count").textContent = `${matchingRows.length.toLocaleString()} records`;
  byId("pagination").hidden = pages <= 1;
  byId("page").textContent = `Page ${page + 1} of ${pages}`;
  byId("previous").disabled = page === 0;
  byId("next").disabled = page + 1 >= pages;
}

function selectView() {
  const requested = location.hash.slice(1);
  const name = Object.hasOwn(views, requested) ? requested : "world";
  activeView = views[name];
  for (const link of navigation) {
    if (link.hash === `#${name}`) link.setAttribute("aria-current", "page");
    else link.removeAttribute("aria-current");
  }
  byId("table-title").textContent = activeView.title;
  const head = byId("columns");
  head.replaceChildren();
  const row = head.insertRow();
  for (const title of activeView.columns) {
    const cell = document.createElement("th");
    cell.scope = "col";
    cell.textContent = title;
    row.append(cell);
  }
  search.value = "";
  findRows();
}

byId("campaign-name").textContent = locationNames.get(1) ?? "Campaign";
byId("campaign-summary").textContent = `Day ${snapshot.tick.toLocaleString()} · ${snapshot.people.length.toLocaleString()} residents · ${events.length.toLocaleString()} events`;
byId("digest").textContent = digest;
search.addEventListener("input", findRows);
byId("previous").addEventListener("click", () => { page -= 1; drawRows(); });
byId("next").addEventListener("click", () => { page += 1; drawRows(); });
window.addEventListener("hashchange", selectView);
selectView();
