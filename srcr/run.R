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
  # topic -> connection ids, shared by every Server handle of this run
  topics <- new.env(parent = emptyenv())
  mgr <- .Call(
    start_,
    url,
    list(
      routes = flatten_routes(x, topics),
      static = flatten_static(x),
      websocket = wrap_websocket(x@websocket, topics),
      max_body = as.numeric(x@max_body),
      # no middleware: they only run for requests that match a route
      not_found = if (!is.null(x@not_found)) {
        wrap_handler(x@not_found, topics = topics, on_error = x@on_error)
      }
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
flatten_routes <- function(app, topics) {
  routes <- app@routes
  middleware <- app@middleware

  list(
    method = vapply(routes, \(r) r@method, character(1)),
    path = vapply(routes, pattern, character(1)),
    handler = lapply(
      routes,
      \(r) {
        wrap_handler(
          r@handler,
          params(r),
          c(middleware, r@middleware),
          topics,
          r@on_error %||% app@on_error
        )
      }
    ),
    n_params = vapply(routes, \(r) length(params(r)), integer(1))
  )
}

# C calls each websocket callback as fn(server, id, ...): turn server and id
# into the Connection the user's callback gets first
wrap_websocket <- function(ws, topics) {
  if (!length(ws)) {
    return(ws)
  }
  ws$on_open <- wrap_ws_open(ws$on_open, topics)
  for (name in c("on_message", "on_close")) {
    ws[[name]] <- wrap_ws(ws[[name]], topics)
  }
  # unsubscribe a leaving client from every topic first, so a failing
  # on_close cannot leave it in the registry (position 4 is kept for C)
  on_close <- ws$on_close
  ws$on_close <- function(server, id) {
    drop_connection(topics, id)
    on_close(server, id)
  }
  ws
}

wrap_ws <- function(fn, topics) {
  force(fn)
  force(topics)
  function(server, id, ...) {
    fn(Connection(id = id, server = Server(ptr = server, topics = topics)), ...)
  }
}

# on_open's argument is the upgrade request: hand it over as a Request
wrap_ws_open <- function(fn, topics) {
  force(fn)
  force(topics)
  function(server, id, req) {
    srv <- Server(ptr = server, topics = topics)
    fn(Connection(id = id, server = srv), as_request(req, srv))
  }
}
