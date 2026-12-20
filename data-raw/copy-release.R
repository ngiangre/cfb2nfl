# One-off: copy the data-latest assets from the public release to the private
# data repository (decision 0077). Reads the public release anonymously and
# writes with CFB2NFL_DATA_TOKEN (Contents: write on the private repo only).
#
#   Rscript data-raw/copy-release.R            # copy, then compare sizes
#
# Needs CFB2NFL_DATA_REPO and CFB2NFL_DATA_TOKEN (see AGENTS.md). Makes 0 CFBD
# calls and does not delete anything: remove the public assets by hand once
# site.yaml has passed from the private source.

pkgload::load_all(quiet = TRUE)

source_repo <- "ngiangre/cfb2nfl"
dest_repo <- data_repo()
tag <- "data-latest"
token <- data_token()

if (identical(source_repo, dest_repo)) {
  stop("CFB2NFL_DATA_REPO is the public repo; set it to the private one.")
}

staging <- tempfile("data-latest-")
dir.create(staging)
on.exit(unlink(staging, recursive = TRUE), add = TRUE)

# The source is public, so no token is sent.
piggyback::pb_download(
  repo = source_repo,
  tag = tag,
  dest = staging,
  overwrite = TRUE,
  .token = ""
)
files <- list.files(staging, full.names = TRUE)
cat(sprintf(
  "Downloaded %d assets (%.0f MB)\n",
  length(files),
  sum(file.size(files)) / 1e6
))

# A release needs a commit to point at; a brand-new repo has none (HTTP 422,
# "Repository is empty"), so seed it with a README.
has_commits <- tryCatch(
  length(gh::gh(
    "GET /repos/{repo}/commits",
    repo = dest_repo,
    per_page = 1,
    .token = token
  )) >
    0L,
  error = function(e) FALSE
)
if (!has_commits) {
  gh::gh(
    "PUT /repos/{repo}/contents/README.md",
    repo = dest_repo,
    message = "Initialize the data repository",
    content = jsonlite::base64_enc(
      "Private data release for cfb2nfl (decision 0077). Assets live on the `data-latest` release.\n"
    ),
    .token = token
  )
}

tags <- tryCatch(
  piggyback::pb_releases(dest_repo, .token = token)$tag_name,
  error = function(e) character()
)
if (!tag %in% tags) {
  piggyback::pb_release_create(dest_repo, tag = tag, .token = token)
  piggyback::.pb_cache_clear()
  if (!tag %in% piggyback::pb_releases(dest_repo, .token = token)$tag_name) {
    stop("Could not create the ", tag, " release on ", dest_repo, ".")
  }
}

# pb_upload() skips work against a cached release listing (2026-11-22).
piggyback::.pb_cache_clear()
for (f in files) {
  cat("Uploading", basename(f), "\n")
  piggyback::pb_upload(
    f,
    repo = dest_repo,
    tag = tag,
    overwrite = TRUE,
    .token = token
  )
}

# Confirm through the API; the listing can lag a fresh upload by a minute.
for (attempt in 1:6) {
  piggyback::.pb_cache_clear()
  on_dest <- piggyback::pb_list(repo = dest_repo, tag = tag, .token = token)
  size <- on_dest$size[match(basename(files), on_dest$file_name)]
  bad <- basename(files)[is.na(size) | size != file.size(files)]
  if (!length(bad)) {
    break
  }
  Sys.sleep(20)
}
if (length(bad)) {
  stop(
    "Not on the private release with the right size: ",
    paste(bad, collapse = ", ")
  )
}
cat(sprintf("All %d assets are on %s (%s).\n", length(files), dest_repo, tag))
