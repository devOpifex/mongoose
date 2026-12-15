#' Websocket
#'
#' Upgrade requests to `path` to a websocket and run R callbacks on its events.
#' Every callback gets the [Connection] first: reply with [send()].
#'
#' @param x [App]
#' @param on_message `function(ws, msg)` called with each message: a
#'   `character` string for text frames, a `raw` vector for binary frames.
#' @param on_open `function(ws, req)` called with the upgrade request: a `list`
#'   with `method`, `path`, `query`, `headers` (names as sent) and `body` (`raw`).
#' @param on_close `function(ws)` called when the client disconnects. Not
#'   called when the server itself stops.
#' @param path `character` path to upgrade, e.g. `"/ws"`.
#' @param ... Passed to methods.
#'
#' @export
websocket := S7::new_generic(
  "x",
  function(x, on_message, on_open = noop, on_close = noop, path = "/ws", ...) {
    S7::S7_dispatch()
  }
)

S7::method(websocket, App) <- function(
  x,
  on_message,
  on_open = noop,
  on_close = noop,
  path = "/ws"
) {
  if (missing(on_message)) {
    stop("Missing `on_message` callback")
  }
  check_callback(on_message, "on_message", 2L)
  check_callback(on_open, "on_open", 2L)
  check_callback(on_close, "on_close", 1L)
  if (!is.character(path) || length(path) != 1L || is.na(path)) {
    stop("`path` must be a single string")
  }

  # C reads this by position: path, on_open, on_message, on_close
  x@websocket <- list(
    path = paste0("/", gsub("^/+", "", path)),
    on_open = on_open,
    on_message = on_message,
    on_close = on_close
  )
  invisible(x)
}

check_callback <- function(callback, name, n) {
  if (!is.function(callback)) {
    stop("`", name, "` must be a function")
  }
  if (length(formals(callback)) < n) {
    stop("`", name, "` must accept at least ", n, " argument(s)")
  }
}

# default on_open / on_close: a named function so generic and method defaults match
noop <- function(ws, ...) NULL

#' Websocket Connection
#'
#' Handle to one websocket client, passed to the [websocket()] callbacks.
#' Holds the connection id, not the connection: safe to keep after the
#' client leaves, [send()] then returns `FALSE`.
#'
#' @param id `double` mongoose connection id
#' @param server external pointer to the running server
#'
#' @export
Connection := S7::new_class(
  package = "mongoose",
  properties = list(
    id = S7::class_double,
    server = S7::class_any
  )
)

S7::method(print, Connection) <- function(x, ...) {
  cat("<mongoose::Connection> id", format(x@id, scientific = FALSE), "\n")
  invisible(x)
}

#' Send
#'
#' Send a message to a websocket client.
#'
#' @param x [Connection]
#' @param message `character` string (text frame) or `raw` vector (binary frame)
#' @param ... Passed to methods.
#'
#' @return `TRUE` if queued, `FALSE` if the client is gone, invisibly.
#'
#' @export
send := S7::new_generic(
  "x",
  function(x, message, ...) S7::S7_dispatch()
)

S7::method(send, Connection) <- function(x, message) {
  if (is.character(message)) {
    if (length(message) != 1L || is.na(message)) {
      stop("`message` must be a single string or a raw vector")
    }
    message <- enc2utf8(message)
  } else if (!is.raw(message)) {
    stop("`message` must be a single string or a raw vector")
  }
  invisible(.Call(ws_send_, x@server, x@id, message))
}
