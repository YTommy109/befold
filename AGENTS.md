<!-- dagayn MCP tools -->
## MCP Tools: dagayn

This project has a dagayn knowledge graph. Use it for structural questions
file scanning cannot answer: callers and dependents, test coverage,
doc-to-code edges, and impact or architecture review. Use Grep/Glob/Read for
exact symbol definitions, literal strings, and whenever the graph is stale;
confirm a graph-derived impact list with grep before calling it complete.

### When to use graph tools

- **Task that names no node or file, or a graph that may be stale**: `get_minimal_context_tool` for graph freshness and the first calls
- **Exploring code**: `semantic_search_nodes_tool` or `query_graph_tool` for structure; Grep for exact names and literals
- **Understanding impact**: `query_graph_tool` with callers_of, then confirm the list with grep
- **Code review**: `review_tool(mode="changes")` first; read its `findings` before
  calling other tools
- **Finding relationships**: `query_graph_tool` with callers_of/callees_of/imports_of/tests_for
- **Architecture questions**: `architecture_analysis_tool(mode="overview")`
  first; read `findings` (with `units` / `unit_edges`) before choosing
  `mode="import_cycles"`

### Tool surface

`dagayn serve` exposes the compact workflow tool surface by default. Use
`dagayn serve --tools ...` when a deployment needs an exact allow-list; the same
allow-list can be supplied with `CRG_TOOLS`. Use `all`, `full`, or `*` to expose
advanced/maintenance tools.

### Default workflow tools

| Tool | Use when |
| ------ | ---------- |
| `get_minimal_context_tool` | Start here: graph freshness, risk, communities, next tools |
| `review_tool` | Primary change review and review drill-down dispatcher |
| `flow_tool` | Execution-flow lists and step-by-step flow paths |
| `architecture_analysis_tool` | Primary architecture review and drill-down dispatcher |
| `refactor_tool` | Planning renames and evidence-ranked refactor suggestions (`mode="dead_code"` is not usable on this Swift codebase — see `.claude/CLAUDE.md`) |
| `query_graph_tool` | Tracing callers, callees, imports, tests, dependencies |
| `semantic_search_nodes_tool` | Finding functions/classes by name or keyword |

### Drill-down tools

| Tool | Use when |
| ------ | ---------- |
| `query_graph_tool(pattern="callers_of")` | Need a wider or deeper blast-radius view |
| `review_tool(mode="affected_flows")` | Need full affected execution-path details |
| `architecture_analysis_tool(mode="import_cycles")` | Need every import cycle between units |

### How to judge analysis output

- Treat graph insights as **evidence-ranked leads**, not automatic truth.
- Prefer outputs that expose metrics, thresholds, counts, reason codes, and
  `truncated`/`total` fields; mention those numbers when making recommendations.
- Check test coverage with `query_graph_tool` pattern="tests_for" before claiming a
  code path is untested.
- For refactors, verify public APIs, dynamic dispatch, generated code, test
  artifacts, and framework entry points before editing.
- If an output is truncated or approximate, narrow with `top_n`, `detail_level`,
  `max_depth`, or a targeted follow-up query before drawing conclusions.

### Workflow

1. Start with `get_minimal_context_tool(task=...)` when the task names no node or file, or the graph may be stale.
2. Use the suggested next tool or a targeted query.
3. For reviews, use `review_tool(mode="changes")` and read `findings`
   first. Call `review_tool(mode="affected_flows")` or `query_graph_tool` only when a finding points there.
4. For architecture work, use
   `architecture_analysis_tool(mode="overview", detail_level="minimal")`
   and read `findings` (with `units` / `unit_edges`) first. Use `mode="import_cycles"` only when a
   finding identifies a cycle.
5. For refactors, use `refactor_tool(mode="suggest")` first, then preview
   renames with `refactor_tool(mode="rename")`. Applying the preview needs `apply_refactor_tool`, which only `dagayn serve --tools all` exposes.

<!-- dagayn markdown policy -->
## Markdown documentation policy: declare dependencies via directive comments

When authoring or editing a Markdown document in this repository, declare
inter-section and inter-document dependencies as HTML directive comments so
they are captured by the dagayn graph (`DEPENDS_ON` / `IMPORTS_FROM` edges)
and discoverable via `query_graph_tool`.

### Required form

```markdown
<!-- <kind> <target> -->
```

`<kind>` MUST be one of: `constrained-by`, `blocked-by`, `supersedes`,
`derived-from`. Choose the kind whose semantics best match the dependency:

| Kind | Use when |
| ---- | -------- |
| `constrained-by` | This section's design is bounded by the referenced document/section |
| `blocked-by` | This item cannot proceed until the referenced item resolves |
| `supersedes` | This document replaces the referenced content |
| `derived-from` | This section is derived from the referenced source |

### Three target shapes

| Dependency type | Target syntax | Example |
| --------------- | ------------- | ------- |
| Within-document section | `#section-slug` | `<!-- derived-from #background -->` |
| Other document (whole file) | `./relative/path.md` | `<!-- blocked-by ./specs/open-issue.md -->` |
| Other document + section | `./path.md#slug` | `<!-- constrained-by ./adr.md#context -->` |

Slugs follow GitHub Markdown rules: lowercase, non-alphanumerics removed,
spaces and hyphens collapsed to `-`. Place the directive immediately under
the heading whose content depends on the target. External URLs
(`http://`, `https://`) are not graph-resolvable — keep them as ordinary
Markdown links, not directive targets.

### When to add a directive

- Section design references an ADR, spec, or research note → `constrained-by` or `derived-from`.
- A document replaces an older one → `supersedes` (place in the new document).
- A spec/task section is blocked on another being resolved → `blocked-by`.
- A later section extends an earlier one non-obviously → `derived-from #earlier-section`.

If no real dependency exists, do not invent one. Directives are signal, not decoration.
