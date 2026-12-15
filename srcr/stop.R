#' On Stop
#'
#' Set a function to run when the server stops, e.g. to close a database
#' connection or shut down `mirai::daemons()`. It runs after the server has
#' closed its connections and freed the port, whether [run()] ends on
#' Ctrl+C or on an error. Calling `on_stop()` again replaces the function.
#'
#' @param x [App]
#' @param fn `function()` called with no arguments.
#' @param ... Passed to methods.
#'
#' @export
on_stop := S7::new_generic("x", function(x, fn, ...) S7::S7_dispatch())

S7::method(on_stop, App) <- function(x, fn) {
  if (!is.function(fn)) {
    stop("`fn` must be a function")
  }
  x@on_stop <- fn
  invisible(x)
}
