#' Serve Static Files
#'
#' Requests under `/<target>/` are served from `directory`, using the full
#' request path: `/static/app.css` is read from `<directory>/static/app.css`.
#'
#' @param x [App]
#' @param directory `character` path to an existing directory
#' @param target `character` URL segment to serve, e.g. `"static"`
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
  x@static <- list(
    root_dir = normalizePath(directory, winslash = "/"),
    target = paste0("/", gsub("^/+|/+$", "", target), "/#")
  )
  invisible(x)
}
