#' Max Body
#'
#' Set the largest request body the server accepts, in bytes. Defaults to
#' 3 MB. A request whose `Content-Length` is larger gets a
#' `413 Content Too Large` reply before its body is read; a chunked upload or
#' websocket message that grows past it has its connection closed.
#' Bodies are held in memory while they arrive, so a large limit lets each
#' client use that much memory.
#'
#' @param x [App]
#' @param bytes `numeric` maximum size of a request body, in bytes.
#' @param ... Passed to methods.
#'
#' @examples
#' app <- App(routes = Routes()) |>
#'   max_body(50 * 1024^2)
#'
#' @export
max_body := S7::new_generic("x", function(x, bytes, ...) S7::S7_dispatch())

S7::method(max_body, App) <- function(x, bytes) {
  if (!is.numeric(bytes) || length(bytes) != 1L || !is.finite(bytes) || bytes <= 0) {
    stop("`bytes` must be a single positive number")
  }
  x@max_body <- as.numeric(bytes)
  invisible(x)
}
