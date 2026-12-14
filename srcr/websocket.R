#' Websocket
#'
#' Upgrade requests to `path` to a websocket and run R callbacks on its events.
#'
#' @param x [App]
#' @param on_message `function` called with each message: a `character`
#'   string for text frames, a `raw` vector for binary frames.
#' @param on_open `function` called with the upgrade request: a `list` with
#'   `method`, `path`, `query`, `headers` (names as sent) and `body`.
#' @param path `character` path to upgrade, e.g. `"/ws"`; not under the
#'   router's base path.
#' @param ... Passed to methods.
#'
#' @export
websocket := S7::new_generic(
  "x",
  function(x, on_message, on_open = noop, path = "/ws", ...) {
    S7::S7_dispatch()
  }
)

S7::method(websocket, App) <- function(
  x,
  on_message,
  on_open = noop,
  path = "/ws"
) {
  if (missing(on_message)) {
    stop("Missing `on_message` callback")
  }
  check_callback(on_message, "on_message")
  check_callback(on_open, "on_open")
  if (!is.character(path) || length(path) != 1L || is.na(path)) {
    stop("`path` must be a single string")
  }

  x@websocket <- list(
    path = paste0("/", gsub("^/+", "", path)),
    on_open = on_open,
    on_message = on_message
  )
  invisible(x)
}

check_callback <- function(callback, name) {
  if (!is.function(callback)) {
    stop("`", name, "` must be a function")
  }
  if (length(formals(callback)) < 1L) {
    stop("`", name, "` must accept at least one argument")
  }
}

# default on_open: a named function so generic and method defaults match
noop <- function(req) NULL
