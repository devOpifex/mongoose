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

#' Server
#'
#' Handle to the running server. Websocket callbacks get it as `ws@server`
#' and route handlers get it as `req$server`. Pass it to [publish()].
#'
#' @param ptr external pointer to the running server
#' @param topics `environment` mapping each topic to the subscribed
#'   connection ids, see [subscribe()]
#'
#' @export
Server := S7::new_class(
  package = "mongoose",
  properties = list(
    ptr = S7::class_any,
    topics = S7::class_environment
  )
)

S7::method(print, Server) <- function(x, ...) {
  cat("<mongoose::Server>", length(x@topics), "topic(s)\n")
  invisible(x)
}

#' Websocket Connection
#'
#' Handle to one websocket client, passed to the [websocket()] callbacks.
#' Holds the connection id, not the connection: safe to keep after the
#' client leaves, [send()] then returns `FALSE`.
#'
#' @param id `double` mongoose connection id
#' @param server [Server] the connection belongs to
#'
#' @export
Connection := S7::new_class(
  package = "mongoose",
  properties = list(
    id = S7::class_double,
    server = Server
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
  invisible(.Call(ws_send_, x@server@ptr, x@id, check_message(message)))
}

# A single string (sent as UTF-8 text) or a raw vector (binary)
check_message <- function(message) {
  if (is.character(message) && length(message) == 1L && !is.na(message)) {
    return(enc2utf8(message))
  }
  if (!is.raw(message)) {
    stop("`message` must be a single string or a raw vector")
  }
  message
}

#' Subscribe
#'
#' Subscribe a websocket client to one or more topics, so it receives what is
#' [publish()]ed to them. A client is unsubscribed from every topic when it
#' disconnects.
#'
#' @param x [Connection]
#' @param topic `character` vector of topic names, matched exactly.
#' @param ... Passed to methods.
#'
#' @return `x`, invisibly.
#'
#' @export
subscribe := S7::new_generic(
  "x",
  function(x, topic, ...) S7::S7_dispatch()
)

S7::method(subscribe, Connection) <- function(x, topic) {
  check_topic(topic)
  # a client that already left got its on_close cleanup: adding it now
  # would leave its id in the registry for good
  if (!.Call(ws_open_, x@server@ptr, x@id)) {
    return(invisible(x))
  }
  for (t in topic) topic_add(x@server@topics, t, x@id)
  invisible(x)
}

#' Unsubscribe
#'
#' Stop sending a websocket client what is published to `topic`. Topics the
#' client is not subscribed to are ignored.
#'
#' @inheritParams subscribe
#'
#' @return `x`, invisibly.
#'
#' @export
unsubscribe := S7::new_generic(
  "x",
  function(x, topic, ...) S7::S7_dispatch()
)

S7::method(unsubscribe, Connection) <- function(x, topic) {
  check_topic(topic)
  for (t in topic) topic_remove(x@server@topics, t, x@id)
  invisible(x)
}

#' Publish
#'
#' Send a message to every client subscribed to `topic`, the sender
#' included.
#'
#' @param x [Server] (`req$server` in a route handler) or [Connection]
#' @param topic `character` single topic name
#' @param message `character` string (text frame) or `raw` vector (binary frame)
#' @param ... Passed to methods.
#'
#' @return The number of clients the message was queued for, invisibly.
#'
#' @export
publish := S7::new_generic(
  "x",
  function(x, topic, message, ...) S7::S7_dispatch()
)

S7::method(publish, Server) <- function(x, topic, message) {
  check_topic(topic, single = TRUE)
  message <- check_message(message)
  ids <- x@topics[[topic]]
  sent <- vapply(ids, \(id) .Call(ws_send_, x@ptr, id, message), logical(1))
  # FALSE: the client is gone; on_close normally cleans up first, so this is a fallback
  for (id in ids[!sent]) topic_remove(x@topics, topic, id)
  invisible(sum(sent))
}

S7::method(publish, Connection) <- function(x, topic, message) {
  publish(x@server, topic, message)
}

check_topic <- function(topic, single = FALSE) {
  ok <- is.character(topic) && length(topic) > 0L &&
    !anyNA(topic) && all(nzchar(topic))
  if (single && length(topic) != 1L) {
    ok <- FALSE
  }
  if (!ok) {
    stop(
      "`topic` must be ",
      if (single) "a single non-NA string" else "non-empty non-NA strings"
    )
  }
}

# Registry: topics env maps each topic to a double vector of connection ids;
# a topic with no ids left is removed
topic_add <- function(topics, topic, id) {
  topics[[topic]] <- union(topics[[topic]], id)
}

topic_remove <- function(topics, topic, id) {
  if (!exists(topic, envir = topics, inherits = FALSE)) {
    return(invisible())
  }
  ids <- setdiff(topics[[topic]], id)
  if (length(ids)) {
    topics[[topic]] <- ids
    return(invisible())
  }
  rm(list = topic, envir = topics)
}

drop_connection <- function(topics, id) {
  for (topic in ls(topics, all.names = TRUE)) {
    topic_remove(topics, topic, id)
  }
}
