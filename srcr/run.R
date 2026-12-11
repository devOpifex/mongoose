#' Run
#'
#' Start the server and block until interrupted (Ctrl+C).
#'
#' @param host `character` address to listen on
#' @param port `integer` port to listen on
#'
#' @export
run <- function(host = "127.0.0.1", port = 8000L) {
  url <- sprintf("http://%s:%d", host, as.integer(port))
  mgr <- .Call(start_, url)
  on.exit(.Call(stop_, mgr), add = TRUE)

  message("Listening on ", url)
  repeat {
    .Call(poll_, mgr, 100L)
  }
}
