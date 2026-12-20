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

# The source is public, but anonymous asset downloads get rate-limited (HTTP
# 403), so send the token; then check every file against the source listing
# and retry what is missing or short.
src_token <- Sys.getenv("GITHUB_PAT", gh::gh_token())
listing <- piggyback::pb_list(repo = source_repo, tag = tag, .token = src_token)
for (attempt in 1:4) {
  todo <- listing$file_name[
    !file.exists(file.path(staging, listing$file_name)) |
      file.size(file.path(staging, listing$file_name)) %in% c(NA, 0) |
      file.size(file.path(staging, listing$file_name)) != listing$size
  ]
  if (!length(todo)) {
    break
  }
  piggyback::pb_download(
    file = todo,
    repo = source_repo,
    tag = tag,
    dest = staging,
    overwrite = TRUE,
    .token = src_token
  )
  Sys.sleep(5)
}
if (length(todo)) {
  stop("Could not download in full: ", paste(todo, collapse = ", "))
}
files <- file.path(staging, listing$file_name)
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

release_exists <- function() {
  rel <- tryCatch(
    gh::gh(
      "GET /repos/{repo}/releases/tags/{tag}",
      repo = dest_repo,
      tag = tag,
      .token = token
    ),
    error = function(e) NULL
  )
  !is.null(rel)
}
if (!release_exists()) {
  piggyback::pb_release_create(dest_repo, tag = tag, .token = token)
  # The listing can lag a new release by a few seconds.
  for (attempt in 1:6) {
    if (release_exists()) {
      break
    }
    Sys.sleep(5)
  }
  if (!release_exists()) {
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
