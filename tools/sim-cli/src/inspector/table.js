"use strict";

const byId = (id) => document.getElementById(id);
const report = JSON.parse(byId("campaign-data").textContent);
const { snapshot, events, legends, digest } = report;
const residents = report.residents?.agents ?? {};
const names = (rows) => new Map(rows.map(({ id, name }) => [id, name]));
const locationNames = names(snapshot.locations);
const personNames = names(snapshot.people);
const factionNames = names(snapshot.organizations);
const institutionNames = names(snapshot.institutions);
const affiliations = (ids, lookup) => ids.map((id) => lookup.get(id) ?? `#${id}`).join(", ") || "—";
const label = (name) => name.replace(/([a-z])([A-Z])/g, "$1 $2");
const platforms = new Map((snapshot.faction_platforms ?? []).map(({ organization, positions }) => [organization, positions]));
const cooperative = snapshot.cooperative;
const associations = new Map((snapshot.associations ?? []).map(entry => [entry.organization, entry]));
const showLifecycle = (cooperative && cooperative.phase !== "Proposed") || associations.size > 0;
const figures = {
  institution: new Map(snapshot.institutions.map((item) => [item.id, item])),
  location: new Map(snapshot.locations.map((item) => [item.id, item])),
  person: new Map(snapshot.people.map((person) => [person.id, person])),
  organization: new Map(snapshot.organizations.map((faction) => [faction.id, faction])),
};
const eventsById = new Map(events.map((event) => [event.id, event]));
const historyColumns = ["Day", "Event", "Location", "People", "Institutions"];
const routineEvents = new Set(["Produced", "Service", "QuayWaterDay", "WorkshopClaimed", "WorkshopPacked", "PlayerControlBound"]);
const eventFields = ({ kind }) => typeof kind === "string" ? [kind, {}] : Object.entries(kind)[0];
const legendLink = (type, subject) => ({ title: subject.name, href: `#legends/${type}/${subject.id}` });
const indexes = { person: legends.people, organization: legends.organizations, location: legends.locations, institution: legends.institutions };
const legendEvents = (type, id) => indexes[type][id] ?? [];
const claims = new Map();
for (const claim of snapshot.reports) {
  if (!claims.has(claim.developer_about)) claims.set(claim.developer_about, []);
  claims.get(claim.developer_about).push(claim);
}
const effects = new Map();
for (const event of events) {
  for (const id of event.causes) {
    if (!effects.has(id)) effects.set(id, []);
    effects.get(id).push(event.id);
  }
}
const memberCount = (id) => snapshot.people.filter((person) => person.memberships.includes(id)).length;

function showPositions(positions) {
  return positions ? `Autonomy ${positions.local_autonomy} · Worker representation ${positions.worker_representation} · Services ${positions.public_services}` : "—";
}

function showProfile(profile) {
  const facts = [`Civic engagement ${profile.civic_engagement}/100`, showPositions(profile.beliefs)];
  if (profile.temperament) facts.push(`Caution ${profile.temperament.caution}/100 · Sociability ${profile.temperament.sociability}/100`);
  if (profile.aspiration) facts.push(`Aspiration · ${label(profile.aspiration)}`);
  return facts.join("\n");
}

function supportShares(support) {
  const shares = Object.entries(support.factions).map(([id, value]) => [factionNames.get(Number(id)), value]);
  shares.push(["Unaffiliated", support.neutral]);
  return shares.sort((a, b) => b[1] - a[1]).map(([name, value]) => `${name} ${value / 100}%`).join(" · ");
}

function routineOutcome(outcome) {
  if (typeof outcome === "string") return label(outcome);
  const [kind, reason] = Object.entries(outcome)[0];
  return `${kind} · ${label(reason)}`;
}

function currentActivity(a, goal) {
  if (!a.task) {
    if (a.abandoned) return "Postponed";
    if (a.retry) return `Retry in ${a.retry} intervals`;
    return a.courtyard_day ? "Courtyard day" : "No active task";
  }
  const { place, progress } = a.task;
  const action = {
    Bed: "Resting", Break: "On a break", Breakfast: "Having breakfast", Locker: "Storing a case",
    Desk: "Checking records", Reception: "Staffing reception", Treatment: "Treatment duty", Packing: "Packing",
  }[place] ?? `Visiting the ${label(place).toLowerCase()}`;
  if (!a.performing) return progress ? `Travelling · ${progress}/${goal.required} retained` : "Travelling";
  if (place === "Waiting") return `Waiting · ${progress} intervals`;
  return `${action} · ${progress}/${goal.required}`;
}

function activityFacts({ activity: a, goal, offstage_cm, case: item }) {
  const site = ({ space, at }) => `${space} · ${at.x}, ${at.z} cm`;
  return [
    ["Last checkpoint", site(a.position)],
    ["Activity", currentActivity(a, goal)],
    ["Selection", label(a.reason)],
    ["Reserved site", goal ? `${label(a.task.place)} · ${goal.destination.space}` : "—"],
    ["Suspended", a.suspended ? `${label(a.suspended.place)} · ${a.suspended.progress} intervals` : "—"],
    ["Last outcome", a.last ? `${label(a.last[0])} · ${routineOutcome(a.last[1])}` : "—"],
    ["Destination", goal ? site(goal.destination) : "—"],
    ["Next connection", goal?.connection ?? "—"],
    ["Off-screen travel", `${offstage_cm} cm`],
    ["Carried case", item == null ? "—" : `#${item}`],
    ["Attendance", a.attended ? "Shift completed" : "No completed shift"],
    ["Activities", `${a.completions} completed · ${a.failures} failed`],
    ["Interruptions", `${a.interruptions} interrupted · ${a.resumptions} resumed`],
  ];
}

function eventTitle(event) {
  const [kind, fields] = eventFields(event);
  if (kind === "EncounterChanged" && typeof fields.action === "string") return `Encounter · ${label(fields.action)}`;
  if (kind === "TestimonyReceived") return `Private testimony · ${personNames.get(event.participants[0])}`;
  if (kind === "IncidentInterpreted") return `Private interpretation · ${label(fields.perspective)}`;
  if (kind === "ReviewOpened") return "Salt House · Review assigned";
  if (kind === "ReviewDecided") return `Private decision · ${label(fields.finding)}`;
  if (kind === "FindingPublished") return `Public finding · ${label(fields.finding)}`;
  if (kind === "Routine") return `${label(fields.place)} · ${routineOutcome(fields.outcome)}`;
  if (kind === "AssociationChanged") {
    const action = fields.action;
    if (typeof action === "string") return { Found: "Association founded", Join: "Joined association", Leave: "Left association", Revoke: "Revoked admissions delegation" }[action];
    if ("Constitute" in action) return `Founded chapter of ${factionNames.get(action.Constitute.template)}`;
    if ("Inspect" in action) return `Counted ${action.Inspect.stock} local supplies`;
    if ("Office" in action) {
      const duty = action.Office.action;
      if (typeof duty === "string") return duty === "Certify" ? "Certified stock inspection" : "Revoked office delegation";
      const [method, person] = Object.entries(duty)[0];
      return `${{ Appoint: "Appointed", Vote: "Voted for", Delegate: "Delegated office duty to", Commission: "Assigned stock inspection to" }[method]} ${personNames.get(person)}`;
    }
    if ("SetAdmissions" in action) return action.SetAdmissions ? "Opened admissions" : "Closed admissions";
    const [operation, target] = Object.entries(action)[0];
    return `${{ Appoint: "Appointed", Vote: "Voted for", Delegate: "Delegated admissions to" }[operation]} ${personNames.get(target)}`;
  }
  if (kind === "CooperativeChanged") {
    return fields.phase === "Dissolved" ? "Cooperative dissolved" : {
      Found: "Cooperative founded", Join: "Joined cooperative", Leave: "Left cooperative",
    }[fields.action];
  }
  if (kind === "Joined" || kind === "Left") {
    return `${kind} ${factionNames.get(fields.organization) ?? "organization"}`;
  }
  if (kind === "LendingOfficeChanged") {
    if (fields.action === "Volunteer") return "Took the lending office";
    if (fields.action === "RevokeDelegate") return "Revoked lending delegation";
    if (fields.action.Delegate) return `Delegated lending to ${personNames.get(fields.action.Delegate.to)}`;
    if (fields.action.SetPublic) return fields.action.SetPublic.open ? "Opened visitor lending" : "Restored resident lending";
  }
  if (kind === "ControlChanged") return `Control passed to ${factionNames.get(fields.after)}`;
  if (kind === "SupportShifted") {
    const change = fields.points > 0 ? "rose" : "fell";
    return `Public support ${change} for ${factionNames.get(fields.organization)}`;
  }
  return {
    WorkshopCompleted: "Completed a paid workshop shift",
    ParcelDelivered: "Delivered clinic supplies",
    LendingTermExpired: "Lending office term expired",
  }[kind] ?? label(kind);
}

function historyRow(event) {
  const [, fields] = eventFields(event);
  return [
    event.tick,
    { title: eventTitle(event), detail: { id: event.id, ...fields, audience: event.audience,
      organizations: event.organizations.length ? affiliations(event.organizations, factionNames) : undefined,
      reports: claims.get(event.id) }, causes: event.causes, effects: effects.get(event.id) },
    locationNames.get(event.location),
    affiliations(event.participants, personNames),
    affiliations(event.institutions, institutionNames),
  ];
}

const historyRows = new Map(events.map((event) => [event.id, historyRow(event)]));

function legendDirectory() {
  const rows = [];
  for (const [type, records] of Object.entries(figures)) {
    for (const subject of records.values()) {
      const refs = legendEvents(type, subject.id);
      const last = eventsById.get(refs.at(-1));
      rows.push([legendLink(type, subject), type === "person" ? "Character" : type[0].toUpperCase() + type.slice(1), refs.length, last ? `Day ${last.tick}` : "—"]);
    }
  }
  return rows.sort((a, b) => a[0].title.localeCompare(b[0].title));
}

function legendProfile(type, subject) {
  const ids = [...legendEvents(type, subject.id)].reverse();
  const facts = type === "person" ? [
    [residents[subject.id] ? "Strategic location" : "Location", locationNames.get(subject.location)],
    ["Employment", institutionNames.get(subject.employment) ?? "—"],
    ["Memberships", affiliations(subject.memberships, factionNames)],
  ] : type === "institution" ? [
    ["Officeholder", personNames.get(subject.officer)],
    ["Owner", factionNames.get(subject.owner)],
    ["Operator", factionNames.get(subject.operator)],
    ["Location", locationNames.get(subject.location)],
  ] : type === "location" ? [
    ["Control", factionNames.get(subject.controller)],
    ["Support", supportShares(subject.support)],
  ] : [
    ["Current members", memberCount(subject.id)],
    ["Public platform", showPositions(platforms.get(subject.id))],
  ];
  if (type === "person" && residents[subject.id]) facts.push(...activityFacts(residents[subject.id]));
  if (type === "person" && subject.condition) {
    const { fatigue, stress, strain, impairment } = subject.condition;
    facts.push(["Energy", 100 - fatigue], ["Stress", stress], ["Strain", strain], ["Mobility impairment", impairment ? "Present" : "Clear"]);
  }
  const charter = type === "organization" && associations.get(subject.id);
  if (charter) {
    facts.unshift(["Status", charter.phase], ["Position", charter.position], ["Selection", charter.selection],
      ["Holder", personNames.get(charter.holder) ?? "Vacant"], ["Deputy for admissions", personNames.get(charter.delegate) ?? "Vacant"],
      ["Term ends", charter.term_end ?? "—"], ["Admissions", charter.admissions_open ? "Open" : "Closed"]);
    if (charter.template) facts.push(["Founding template", factionNames.get(charter.template)]);
    for (const office of charter.offices ?? []) {
      facts.push([office.name, [office.selection, label(office.responsibility), personNames.get(office.holder) ?? "Vacant",
        office.deputy ? `Deputy ${personNames.get(office.deputy)}` : null, office.term_end ? `Until day ${office.term_end}` : null].filter(Boolean).join(" · ")]);
    }
    if (charter.objective) {
      const task = charter.inspection;
      facts.push(["Stock inspection", [
        institutionNames.get(charter.objective.institution), task?.certified ? "Certified" : task ? "In progress" : "Pending assignment",
        `${task?.visits ?? 0}/${charter.objective.visits} visits`, task ? personNames.get(task.worker) : null,
        task?.stock != null ? `Last count ${task.stock}` : null,
      ].filter(Boolean).join(" · ")]);
    }
  }
  if (type === "person" && subject.initial_beliefs) {
    facts.push(["Initial beliefs", showPositions(subject.initial_beliefs)], ["Current beliefs", showPositions(subject.profile.beliefs)]);
    for (const memory of legends.memories[subject.id] ?? []) {
      facts.push([`Memory · ${personNames.get(memory.peer)}`, {
        title: `Day ${eventsById.get(memory.cause).tick} · ${label(memory.kind)}`, href: `#history/${memory.cause}`,
      }]);
    }
    for (const tie of subject.relationships ?? []) {
      const peer = figures.person.get(tie.peer);
      facts.push([peer?.name ?? String(tie.peer), `Familiarity ${tie.familiarity} · Trust ${tie.trust} · Respect ${tie.respect} · Affection ${tie.affection} · Resentment ${tie.resentment}`]);
    }
  }
  if (type === "organization" && subject.id === cooperative?.organization) {
    facts.unshift(["Status", cooperative.phase]);
    const founding = ids.map((id) => eventsById.get(id)).find(({ kind }) => kind.CooperativeChanged?.action === "Found");
    if (founding) {
      facts.push(["Founded", `Day ${founding.tick}`]);
      const founder = figures.person.get(founding.participants[0]);
      if (founder) facts.push(["Founder", legendLink("person", founder)]);
    }
  }
  if (ids.length) {
    const first = eventsById.get(ids.at(-1)).tick;
    const last = eventsById.get(ids[0]).tick;
    facts.push(["Recorded activity", first === last ? `Day ${first}` : `Days ${first}–${last}`]);
  }
  return {
    title: `${subject.name} · Timeline`,
    columns: historyColumns,
    rows: ids.map((id) => historyRows.get(id)),
    keyRows: ids.filter((id) => !routineEvents.has(eventFields(eventsById.get(id))[0])).map((id) => historyRows.get(id)),
    subject: { title: subject.name, back: { title: "All Legends", href: "#legends" }, facts },
  };
}

const views = {
  world: {
    title: "Locations",
    columns: ["Location", "Controller", "Welfare", "Condition", "Public support"],
    rows: snapshot.locations.map((place) => [
      legendLink("location", place), factionNames.get(place.controller), `${place.welfare}/100`, `${place.condition}/100`, supportShares(place.support),
    ]),
  },
  characters: {
    title: "Characters",
    columns: ["Name", "Location", "Employment", "Scheduled activity", "Memberships", "Profile"],
    rows: snapshot.people.map((person) => [
      legendLink("person", person),
      locationNames.get(person.location),
      institutionNames.get(person.employment) ?? "—",
      person.scheduled_activity ? label(person.scheduled_activity) : "—",
      affiliations(person.memberships, factionNames),
      person.profile ? {
        title: `Fabrication ${person.profile.fabrication}/100`,
        detail: showProfile(person.profile),
      } : "—",
    ]),
  },
  factions: {
    title: "Factions",
    columns: ["Faction", "Members", "Public platform", ...(showLifecycle ? ["Status"] : [])],
    rows: snapshot.organizations.map((faction) => [
      legendLink("organization", faction),
      memberCount(faction.id),
      showPositions(platforms.get(faction.id)),
      ...(showLifecycle ? [faction.id === cooperative?.organization ? cooperative.phase : associations.get(faction.id)?.phase ?? "Active"] : []),
    ]),
  },
  institutions: {
    title: "Institutions",
    columns: ["Institution", "Type", "Location", "Operator", "Officer", "Stock"],
    rows: snapshot.institutions.map((institution) => [
      legendLink("institution", institution), label(institution.kind), locationNames.get(institution.location),
      factionNames.get(institution.operator), personNames.get(institution.officer), institution.stock,
    ]),
  },
  history: {
    title: "History",
    columns: historyColumns,
    rows: Array.from(historyRows.values()).reverse(),
  },
  legends: {
    title: "Legends directory",
    columns: ["Name", "Type", "Recorded events", "Last recorded day"],
    rows: legendDirectory(),
  },
};

if (Object.keys(residents).length) {
  const columns = ["Last checkpoint", "Activity", "Selection", "Reserved site", "Suspended", "Last outcome"];
  views.residents = {
    title: "Resident activities",
    columns: ["Person", ...columns],
    rows: Object.entries(residents).map(([id, resident]) => {
      const person = figures.person.get(Number(id));
      const facts = new Map(activityFacts(resident));
      return [{ ...legendLink("person", person), title: `#${id} · ${person.name}` }, ...columns.map(key => facts.get(key))];
    }),
  };
  byId("views").querySelector('[href="#residents"]').hidden = false;
}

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
const timeline = byId("timeline");
const navigation = Array.from(byId("views").querySelectorAll("a"));
const pageSize = 50;
let activeView;
let page = 0;
let matchingRows = [];

function findRows() {
  const term = search.value.trim().toLocaleLowerCase();
  const rows = timeline.value === "key" && activeView.keyRows ? activeView.keyRows : activeView.rows;
  matchingRows = term ? rows.filter((row) => row.some((value) => {
    const text = value && typeof value === "object"
      ? `${value.title} ${JSON.stringify(value.detail ?? "")} ${(value.causes ?? []).join(" ")}`
      : String(value);
    return text.toLocaleLowerCase().includes(term);
  })) : rows;
  page = 0;
  drawRows();
}

function cellValue(cell, value) {
  if (value == null || typeof value !== "object") {
    cell.textContent = value ?? "—";
    return;
  }
  if (value.href) {
    const link = document.createElement("a");
    updateLink(link, value);
    cell.append(link);
    return;
  }
  const details = document.createElement("details");
  const summary = document.createElement("summary");
  summary.textContent = value.title;
  const content = document.createElement("pre");
  content.className = "detail";
  content.textContent = typeof value.detail === "string" ? value.detail : JSON.stringify(value.detail, null, 2);
  details.append(summary);
  for (const [title, ids] of [["Recorded causes", value.causes], ["Recorded consequences", value.effects]]) {
    if (!ids?.length) continue;
    const heading = document.createElement("p");
    heading.className = "evidence-label";
    heading.textContent = title;
    const evidence = document.createElement("ul");
    evidence.className = "evidence";
    evidence.setAttribute("aria-label", title);
    for (const id of ids) {
      const event = eventsById.get(id);
      const cause = document.createElement("li");
      const link = document.createElement("a");
      updateLink(link, { title: `Day ${event.tick} · ${eventTitle(event)}`, href: `#history/${id}` });
      cause.append(link);
      evidence.append(cause);
    }
    details.append(heading, evidence);
  }
  details.append(content);
  cell.append(details);
}

function updateLink(link, { title, href }) {
  link.textContent = title;
  link.href = href;
  link.className = "record-link";
}

function showSubject(subject) {
  byId("subject").hidden = !subject;
  const facts = byId("subject-facts");
  facts.replaceChildren();
  if (!subject) return;
  updateLink(byId("subject-return"), subject.back);
  byId("subject-name").textContent = subject.title;
  for (const [title, value] of subject.facts) {
    const entry = document.createElement("div");
    const term = document.createElement("dt");
    term.textContent = title;
    const definition = document.createElement("dd");
    cellValue(definition, value);
    entry.append(term, definition);
    facts.append(entry);
  }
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
  const [requested, ...parts] = location.hash.slice(1).split("/");
  const name = Object.hasOwn(views, requested) ? requested : "world";
  activeView = views[name];
  if (name === "legends" && parts.length === 2) {
    const [type, id] = parts;
    const subject = Object.hasOwn(figures, type) ? figures[type].get(Number(id)) : undefined;
    if (subject) activeView = legendProfile(type, subject);
  } else if (name === "history" && parts.length === 1) {
    const event = eventsById.get(Number(parts[0]));
    if (event) {
      activeView = {
        title: `Event ${event.id}`,
        columns: historyColumns,
        rows: [historyRows.get(event.id)],
        subject: { title: eventTitle(event), back: { title: "All history", href: "#history" }, facts: [] },
      };
    }
  }
  showSubject(activeView.subject);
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
  byId("search-label").textContent = activeView === views.legends ? "Find a person, place, institution or organization" : "Filter records";
  byId("timeline-options").hidden = !activeView.keyRows;
  timeline.value = activeView.keyRows?.length ? "key" : "all";
  search.value = "";
  findRows();
  if (activeView.subject) {
    window.scrollTo(0, 0);
    byId("subject-name").focus({ preventScroll: true });
  }
}

byId("campaign-name").textContent = locationNames.get(1) ?? "Campaign";
byId("campaign-summary").textContent = `Day ${snapshot.tick.toLocaleString()} · ${snapshot.people.length.toLocaleString()} residents · ${events.length.toLocaleString()} events`;
if (report.residents) byId("campaign-summary").textContent += ` · Interval ${report.residents.interval}/${report.residents.intervals}`;
byId("digest").textContent = digest;
search.addEventListener("input", findRows);
timeline.addEventListener("change", findRows);
byId("previous").addEventListener("click", () => { page -= 1; drawRows(); });
byId("next").addEventListener("click", () => { page += 1; drawRows(); });
window.addEventListener("hashchange", selectView);
selectView();
