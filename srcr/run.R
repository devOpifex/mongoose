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
      websocket = wrap_websocket(x@websocket)
    )
  )
  on.exit(.Call(stop_, mgr), add = TRUE)
  # added after stop_, so it runs once the port is free
  on.exit(x@on_stop(), add = TRUE)

  cat("Listening on ", url, "\n")
  # the loop keeps R busy, so later never runs its callbacks on its own:
  # run them each turn, this is where promise handlers send their replies
  run_later <- if (requireNamespace("later", quietly = TRUE)) {
    function() later::run_now(0)
  } else {
    function() invisible()
  }
  repeat {
    .Call(poll_, mgr, 100L)
    run_later()
  }
}

# Turn the App into the plain list C reads: parallel method, path and
# n_params vectors plus a list of handlers, with :params turned into
# mongoose * patterns
flatten_routes <- function(app) {
  routes <- app@routes@routes
  middleware <- app@middleware

  list(
    method = vapply(routes, \(r) r@method, character(1)),
    path = vapply(routes, pattern, character(1)),
    handler = lapply(
      routes,
      \(r) wrap_handler(r@handler, params(r), middleware)
    ),
    n_params = vapply(routes, \(r) length(params(r)), integer(1))
  )
}

# C calls each websocket callback as fn(server, id, ...): turn server and id
# into the Connection the user's callback gets first
wrap_websocket <- function(ws) {
  if (!length(ws)) {
    return(ws)
  }
  for (name in c("on_open", "on_message", "on_close")) {
    ws[[name]] <- wrap_ws(ws[[name]])
  }
  ws
}

wrap_ws <- function(fn) {
  force(fn)
  function(server, id, ...) fn(Connection(id = id, server = server), ...)
}
