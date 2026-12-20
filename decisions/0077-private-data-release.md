# 0077 — The data release is private

- **Status:** Accepted
- **Date:** 2026-12-19

## Context

The public `data-latest` release served 30 assets, including the 569 MB
`cfb2nfl.duckdb` and raw-shaped CFBD tables, and the Data page told readers to
download the DuckDB. CFBD's terms (section 5) bar publishing API data as a
standalone dataset or bulk download; displaying factual data inside a larger
product and publishing derived outputs are allowed. No written permission was
asked for.

## Decision

Move the release to a private repository named by the Actions variable
`CFB2NFL_DATA_REPO`, read and written with a fine-grained token in the secret
`CFB2NFL_DATA_TOKEN`. The public site keeps rendering derived outputs. Fixtures
commit only nflverse rows (CFBD fixtures are built locally from `data/`). Not
chosen: waiting for the operator's permission (can be asked in parallel), a
split public/private release (kept as a later option for derived tables).

## Hypotheses / expectations

CI works unchanged apart from the token; the site build is no slower.

## Consequences

The token expires and must be rotated; fork PRs get no data. The old public
assets are deleted only after a site build passes from the private source.
Readers lose the download and build their own bundle. Whether the Explorer
assets count as reasonable display is a judgement call to settle with the
operator.

## Outcome / what we learned

The site build ran from the private source (`site.yaml` run 50569442306
passed, pipeline 0.9 min, render 6.1 min), so the 30 public assets and then
the public `data-latest` release were deleted. CI is unchanged apart from the
token. Fork PRs get no data, so their CFBD-fixture tests skip. The operator
was not emailed: the Explorer assets stay as display of derived rows, a
judgement call the maintainer accepted. The fine-grained token expires within
a year and needs rotating.

F30 slice 1b: CFBD fixtures ship as a single private release asset,
`fixtures-cfbd.tar.gz` on `data-latest`, which `check.yaml` restores with
`restore_cfbd_fixtures()` (one small download, no data tables or targets store
needed). Republish it with `Rscript data-raw/publish-fixtures.R --yes --publish`
whenever `data-raw/make-fixtures.R` changes.
