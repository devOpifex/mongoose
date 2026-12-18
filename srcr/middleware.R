#' Middleware
#'
#' Run a handler before the routes. Middleware are plain handlers,
#' `function(req)` taking a [Request], run in the order added and before the route's handler.
#' A middleware returns either:
#'
#' - a [Response], which is sent at once: the handler and any later
#'   middleware do not run;
#' - `NULL`, to go on with the same request;
#' - the [Request], changed (e.g. with [set_local()]), to go on with it;
#' - a promise of one of the above.
#'
#' Middleware only run for requests that match a route: they skip
#' static files and 404s, including a [not_found()] handler.
#'
#' @param x [App]
#' @param fn `function(req)`, as for a [Route] handler.
#' @param path `character` prefix, e.g. `"/api"`, which matches `/api` and
#'   `/api/...`. `NULL`, the default, runs it for every route.
#' @param ... Passed to methods.
#'
#' @examples
#' app <- App(routes = Routes()) |>
#'   middleware(\(req) {
#'     if (is.na(req@headers["x-token"])) Response("Unauthorized", 401L)
#'   }, path = "/api") |>
#'   middleware(\(req) set_local(req, "user", "alice"))
#'
#' @export
middleware := S7::new_generic(
  "x",
  function(x, fn, path = NULL, ...) S7::S7_dispatch()
)

S7::method(middleware, App) <- function(x, fn, path = NULL) {
  check_callback(fn, "fn", 1L)
  if (!is.null(path)) {
    if (!is.character(path) || length(path) != 1L || is.na(path)) {
      stop("`path` must be a single string")
    }
    path <- paste0("/", gsub("^/+|/+$", "", path))
    # "/" is every path
    if (path == "/") path <- NULL
  }
  x@middleware <- append(x@middleware, list(list(path = path, fn = fn)))
  invisible(x)
}

# "/api" matches "/api" and "/api/...", not "/apix"; NULL matches everything
matches_prefix <- function(path, prefix) {
  is.null(prefix) || path == prefix || startsWith(path, paste0(prefix, "/"))
}
