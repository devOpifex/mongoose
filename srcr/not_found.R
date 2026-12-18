#' Not Found
#'
#' Set the handler for requests that match no route and no [static()]
#' directory. It is a plain handler, `function(req)` taking a [Request] and
#' returning a [Response] or a promise of one, like a route handler
#' (see [handlers]).
#' Set the status yourself, e.g. `404L`: it is not forced.
#' Without one, the server replies with a plain `404 Not Found`.
#' Calling `not_found()` again replaces the handler.
#'
#' Middleware do not run for it, see [middleware()].
#' A missing file under a [static()] target still gets the built-in 404.
#'
#' @param x [App]
#' @param fn `function(req)`, as for a route handler, see [handlers].
#' @param ... Passed to methods.
#'
#' @examples
#' app <- App() |>
#'   not_found(\(req) {
#'     Response(
#'       sprintf("<h1>Nothing at %s</h1>", req@path),
#'       404L,
#'       c("Content-Type" = "text/html; charset=utf-8")
#'     )
#'   })
#'
#' @export
not_found := S7::new_generic("x", function(x, fn, ...) S7::S7_dispatch())

S7::method(not_found, App) <- function(x, fn) {
  check_callback(fn, "fn", 1L)
  x@not_found <- fn
  invisible(x)
}
