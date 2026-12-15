# htmltools bodies, rendered as in ambiorix: as.character() on a tag drops its
# htmlDependencies, so a full document (one with an <html> tag) has them
# resolved and written into its <head>: local files inline, remote ones as
# links. A fragment is rendered without them.
is_htmltools <- function(x) {
  inherits(x, c("shiny.tag", "shiny.tag.list", "html"))
}

render_html <- function(x) {
  if (!inherits(x, c("shiny.tag", "shiny.tag.list"))) {
    # htmltools::HTML(): already a string
    return(paste0(as.character(x), collapse = "\n"))
  }

  q <- htmltools::tagQuery(x)

  if (!length(q$closest("html")$selectedTags())) {
    return(as.character(htmltools::renderTags(x)$html))
  }

  deps <- htmltools::resolveDependencies(
    dependencies = htmltools::findDependencies(x)
  )
  inline_deps <- inline_dependencies(deps)

  # htmltools::renderDependencies(..., srcType = "href") does not work
  rendered_deps <- htmltools::renderDependencies(deps)
  href_deps <- grep("http", strsplit(rendered_deps, "\n")[[1L]], value = TRUE)
  href_deps <- paste0(href_deps, collapse = "\n")

  # add <body> if not present, enclosing all children in it; <head> tags are
  # extracted by htmltools::renderTags
  if (!length(q$find("body")$selectedTags())) {
    q$closest("html")$empty()$append(htmltools::tags$body(x$children))
  }

  if (!length(q$find("head")$selectedTags())) {
    q$closest("html")$prepend(htmltools::tags$head())
  }

  # only the first <head>: append() appends to every selected tag
  q$closest("html")$find("head")$filter(
    function(x, i) i == 1L
  )$prepend(
    htmltools::tags$meta(charset = "UTF-8")
  )$append(
    htmltools::HTML(href_deps),
    inline_deps
  )

  # placeholder for the head content renderTags collects
  q$closest("html")$prepend(htmltools::HTML(
    "<head>\n<!--HEAD_CONTENT-->\n</head>"
  ))
  rendered <- htmltools::renderTags(q$allTags())

  paste0(
    "<!DOCTYPE html>\n",
    sub(
      pattern = "<!--HEAD_CONTENT-->",
      replacement = rendered$head,
      x = rendered$html,
      fixed = TRUE
    )
  )
}

inline_dependencies <- function(deps) {
  lapply(deps, function(dep) {
    if (!length(dep$src) || !length(dep$src$file)) {
      return(NULL)
    }

    inline <- function(file, tag) {
      content <- paste0(
        readLines(file.path(dep$src$file, file), warn = FALSE),
        collapse = "\n"
      )
      tag(htmltools::HTML(content))
    }

    list(
      lapply(dep$script, inline, tag = htmltools::tags$script),
      lapply(dep$stylesheet, inline, tag = htmltools::tags$style)
    )
  })
}
