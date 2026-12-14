#' Run
#'
#' Start the server and block until interrupted (Ctrl+C).
#'
#' @param x [App] to serve
#' @param ... Passed to methods.
#'
#' @export
run := S7::new_generic("x")

S7::method(run, App) <- function(x, host = "127.0.0.1", port = 8000L) {
  url <- sprintf("http://%s:%d", host, as.integer(port))
  mgr <- .Call(
    start_,
    url,
    list(
      routes = flatten_routes(x),
      static = x@static,
      websocket = x@websocket
    )
  )
  on.exit(.Call(stop_, mgr), add = TRUE)

  message("Listening on ", url)
  repeat {
    .Call(poll_, mgr, 100L)
  }
}

# Turn the App into the plain list C reads: parallel method, path and
# n_params vectors plus a list of handlers, with the router's base path
# applied and :params turned into mongoose * patterns
flatten_routes <- function(app) {
  router <- app@routes
  routes <- router@routes@routes

  list(
    method = vapply(routes, \(r) r@method, character(1)),
    path = vapply(
      routes,
      \(r) paste0(router@base_path, pattern(r)),
      character(1)
    ),
    handler = lapply(routes, \(r) wrap_handler(r@handler, params(r))),
    n_params = vapply(routes, \(r) length(params(r)), integer(1))
  )
}
