#' Request
#'
#' What every route handler and middleware receives, and the second argument
#' of a websocket `on_open` callback. Built by the server, not by you.
#'
#' @param method `character` HTTP method, e.g. `"GET"`.
#' @param path `character` path, without the query string.
#' @param query `character` raw query string, without the `?`: use
#'   [parse_query()] to parse it.
#' @param headers Named `character` vector, lowercase names.
#' @param body `raw` vector: use `rawToChar()` for text, [parse_multipart()]
#'   or [parse_urlencoded()] for forms.
#' @param params `list` of the path's `:param` values, e.g. `req@params$id`.
#' @param remote_addr `character` IP address of the client, e.g.
#'   `"127.0.0.1"`. Behind a reverse proxy, this is the proxy's address.
#' @param remote_port `integer` port of the client.
#' @param server [Server], to [publish()] to websocket topics.
#' @param locals `list` of values set by [set_local()], e.g. by [middleware()].
#'
#' @section Properties:
#' `cookies` is read-only: the cookies the request sent, parsed when read,
#' see [parse_cookies()].
#'
#' @export
Request := S7::new_class(
  package = "mongoose",
  properties = list(
    method = S7::class_character,
    path = S7::class_character,
    query = S7::class_character,
    headers = S7::class_character,
    body = S7::class_raw,
    params = S7::class_list,
    remote_addr = S7::class_character,
    remote_port = S7::class_integer,
    # defined in websocket.R: Collate loads it first
    server = Server,
    locals = S7::class_list,
    cookies = S7::new_property(
      S7::class_list,
      getter = function(self) parse_cookies(self)
    )
  )
)

S7::method(print, Request) <- function(x, ...) {
  cat("<mongoose::Request>", x@method, x@path, "\n")
  invisible(x)
}

#' Set a local
#'
#' Store a value on the request for later middleware and the handler, which
#' read it as `req@locals$<name>`. `value = NULL` removes it.
#'
#' @param x [Request]
#' @param name `character` single name.
#' @param value Any R value.
#' @param ... Passed to methods.
#'
#' @return `x` with the local set: return it from middleware.
#'
#' @examples
#' app <- App() |>
#'   middleware(\(req) set_local(req, "user", "alice"))
#'
#' @export
set_local := S7::new_generic(
  "x",
  function(x, name, value, ...) S7::S7_dispatch()
)

S7::method(set_local, Request) <- function(x, name, value) {
  if (!is_string(name) || !nzchar(name)) {
    stop("`name` must be a single non-empty string")
  }
  x@locals[[name]] <- value
  x
}

# The list C sends -> Request: lowercase header names, name the :params
# (C sends their values in path order)
as_request <- function(req, server, params = character()) {
  headers <- req$headers
  names(headers) <- tolower(names(headers))
  values <- req$params
  names(values) <- params
  Request(
    method = req$method,
    path = req$path,
    query = req$query,
    headers = headers,
    body = req$body,
    params = as.list(values),
    remote_addr = req$remote_addr,
    remote_port = req$remote_port,
    server = server
  )
}
