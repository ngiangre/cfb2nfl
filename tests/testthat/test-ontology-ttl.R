# cfb.ttl is generated from model.yml (decision 0060, D5): the committed file
# must equal a fresh render, and the reasoner must find it coherent.

robot_command <- function() {
  jar <- Sys.getenv("ROBOT_JAR")
  if (nzchar(jar) && file.exists(jar)) {
    return(c(Sys.which("java"), "-jar", jar))
  }
  exe <- Sys.which("robot")
  if (!nzchar(exe)) {
    exe <- path.expand("~/bin/robot")
    if (!file.exists(exe)) {
      return(NULL)
    }
  }
  exe
}

test_that("the committed cfb.ttl matches model.yml", {
  committed <- app_sys("ontology", "cfb.ttl")
  skip_if(!nzchar(committed) || !file.exists(committed), "no cfb.ttl")
  expect_identical(
    readLines(committed),
    write_ontology_ttl(read_semantic_model())
  )
})

test_that("write_ontology_ttl is deterministic and declares the alignment", {
  model <- read_semantic_model()
  lines <- write_ontology_ttl(model)
  expect_identical(lines, write_ontology_ttl(model))
  expect_true("cfb:person" %in% sub("^(\\S+).*", "\\1", lines))
  expect_true(any(grepl(
    "skos:exactMatch cco:ont00001262",
    lines,
    fixed = TRUE
  )))
  expect_true(any(grepl("skos:notation \"NFL\"", lines, fixed = TRUE)))
})

test_that("composite keys reach the Turtle column by column, paired by position", {
  lines <- write_ontology_ttl(read_semantic_model())
  at <- grep(":column_fact_play_defense_side$", lines)
  block <- lines[at:(at + 6L)]
  expect_true(any(grepl(
    ":referencesColumn :column_fact_team_game_side",
    block,
    fixed = TRUE
  )))
  expect_true(any(grepl(
    "fact_play(game_identifier, defense_side) -> fact_team_game(game_identifier, side)",
    block,
    fixed = TRUE
  )))
})

test_that("the reasoner finds no unsatisfiable class", {
  cmd <- robot_command()
  skip_if(
    is.null(cmd),
    "ROBOT is not installed (set ROBOT_JAR or put robot on PATH)"
  )
  ttl <- app_sys("ontology", "cfb.ttl")
  skip_if(!nzchar(ttl) || !file.exists(ttl), "no cfb.ttl")
  out <- suppressWarnings(system2(
    cmd[[1]],
    c(cmd[-1], "reason", "--reasoner", "ELK", "--input", ttl),
    stdout = TRUE,
    stderr = TRUE
  ))
  expect_null(attr(out, "status"), info = paste(out, collapse = "\n"))
})
