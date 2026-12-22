#' Serve Static Files
#'
#' Requests under `/<target>/` are served from `directory`, without the target:
#' with `static("www", target = "static")`, `/static/app.css` is read from
#' `www/app.css`.
#'
#' Call it once per directory to serve several. Calling it again with a
#' `target` already set replaces that target's directory. When targets are
#' nested, e.g. `"assets"` and `"assets/img"`, the longer one is matched first.
#'
#' @param x [App]
#' @param directory `character` path to an existing directory, its full path
#'   must not contain a comma
#' @param target `character` URL segment to serve, e.g. `"static"`, must not
#'   contain any of `*`, `?`, `#`, `,` or `=`
#' @param ... Passed to methods.
#'
#' @export
static := S7::new_generic(
  "x",
  function(x, directory, target = "static", ...) S7::S7_dispatch()
)

S7::method(static, App) <- function(x, directory, target = "static") {
  if (!dir.exists(directory)) {
    stop("`directory` must be an existing directory")
  }
  target <- gsub("^/+|/+$", "", target)
  if (!nzchar(target)) {
    stop("`target` must not be empty")
  }
  # a wildcard would match URIs that the literal prefix in root_dir does not:
  # mongoose then looks them up from the filesystem root
  if (grepl("[*?#,=]", target)) {
    stop("`target` must not contain any of * ? # , =")
  }
  directory <- normalizePath(directory, winslash = "/")
  # mongoose splits root_dir on commas
  if (grepl(",", directory, fixed = TRUE)) {
    stop("`directory` must not contain a comma")
  }
  # keyed by target: setting one again replaces its directory
  statics <- x@static
  statics[[target]] <- list(
    # "/prefix=dir": mongoose strips the prefix before looking up the file
    root_dir = paste0("/", target, "=", directory),
    target = paste0("/", target, "/#")
  )
  x@static <- statics
  invisible(x)
}

# Turn the App's static mounts into the plain list C reads: parallel
# root_dir and target vectors, longest target first so a nested one
# matches before its parent
flatten_static <- function(app) {
  statics <- app@static[order(-nchar(names(app@static)))]
  list(
    root_dir = vapply(
      statics,
      \(s) s$root_dir,
      character(1),
      USE.NAMES = FALSE
    ),
    target = vapply(statics, \(s) s$target, character(1), USE.NAMES = FALSE)
  )
}
