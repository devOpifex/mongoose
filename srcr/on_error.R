#' On Error
#'
#' Set the reply sent when a handler, a middleware or the [not_found()]
#' handler fails: it errors, returns something other than a [Response], or
#' its promise rejects. `fn(req, error)` gets the [Request] as middleware left
#' it, with any [set_local()] values, and the condition, and must return a
#' [Response] (not a promise); set the status yourself, e.g. `500L`. The
#' default logs the error to stderr and replies with a plain
#' `500 Internal Server Error`; the default is also used if `fn` itself
#' errors or returns anything else. Calling `on_error()` again replaces it.
#'
#' @param x [App]
#' @param fn `function(req, error)`.
#' @param ... Passed to methods.
#'
#' @examples
#' app <- App() |>
#'   on_error(\(req, error) {
#'     message(conditionMessage(error))
#'     Response(
#'       '{"error":"internal"}',
#'       500L,
#'       c("Content-Type" = "application/json")
#'     )
#'   })
#'
#' @export
on_error := S7::new_generic("x", function(x, fn, ...) S7::S7_dispatch())

S7::method(on_error, App) <- function(x, fn) {
  check_callback(fn, "fn", 2L)
  x@on_error <- fn
  invisible(x)
}
