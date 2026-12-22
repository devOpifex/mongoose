
# mongoose

<!-- badges: start -->
<!-- badges: end -->

{mongoose} is a webserver for R built on mongoose.c

## Installation

You can install the development version of mongoose from [GitHub](https://github.com/) with:

``` r
# install.packages("pak")
pak::pak("devOpifex/mongoose")
```

## Example

A small web server with a few routes:

```r
library(mongoose)

app <- App() |>
  GET("/hello", \(req) Response("Hello from R!")) |>
  POST("/echo", \(req) Response(req@body)) |>
  GET("/whoami", \(req) {
    Response(paste("You sent", req@method, req@path, "with query", req@query))
  }) |>
  GET("/json", \(req) {
    Response(
      '{"ok":true}',
      status = 201L,
      headers = c("Content-Type" = "application/json")
    )
  }) |>
  GET("/bytes", \(req) Response(as.raw(c(0x48, 0x69, 0x0a)))) |>
  GET("/users/:id", \(req) Response(paste("User", req@params$id))) |>
  GET("/error", \(req) stop("boom"))

run(app, port = 3000L)
```

`run()` blocks until you press Ctrl+C.

## Requests

A handler gets the request as a `Request`, whose properties are read with `@`:

- `method`, `path` and `query` are strings; `parse_query(req)` parses the
  query string into a named `list`.
- `headers` is a named `character` vector, names lowercased.
- `body` is a `raw` vector, as sent: it may be binary. Use `rawToChar()` for
  text, e.g. `jsonlite::fromJSON(rawToChar(req@body))`, or
  `parse_multipart(req)` / `parse_urlencoded(req)` for forms.
- `params` is a `list` of the path's `:param` values, e.g. `req@params$id`.
- `remote_addr` and `remote_port` are the client's IP address and port.
- `cookies` is a named `list` of the cookies sent, see [Cookies](#cookies).
- `locals` is a `list` of values middleware stored with `set_local()`.
- `server` is the running `Server`, to `publish()` to websocket topics.

## Responses

Every handler takes the request and returns a `Response`:

```r
Response(body = raw(), status = 200L, headers = character())
```

- `body` is a single string, sent as UTF-8, or a `raw` vector.
- `status` is an HTTP status code between 100 and 599.
- `headers` is a named `character` vector. Repeat a name to send a header more
  than once. Use `set_cookie()` for cookies, see [Cookies](#cookies).

When `headers` has no `Content-Type` and `body` is not empty, it defaults to
`text/plain; charset=utf-8` for a string and `application/octet-stream` for a
`raw` vector. The server always sets `Content-Length`, so `headers` may not.

```r
app <- App() |>
  GET("/old", \(req) Response(status = 301L, headers = c(Location = "/new"))) |>
  DELETE("/users/:id", \(req) Response(status = 204L))
```

A handler that errors, or returns anything other than a `Response`, gets a
`500 Internal Server Error`; the server keeps running.

### HTML

Send HTML as a string with a `Content-Type` header, e.g. from
[htmltools](https://rstudio.github.io/htmltools/) with `as.character()`
(which does not include `htmlDependencies`).

A form that uploads a file, read back with `parse_multipart()`
(`parse_urlencoded()` reads a form sent without `enctype`):

```r
library(htmltools)

html <- c("Content-Type" = "text/html; charset=utf-8")

app <- App() |>
  GET("/form", \(req) {
    Response(
      as.character(tags$html(
        tags$body(
          tags$form(
            action = "/upload",
            method = "post",
            enctype = "multipart/form-data",
            tags$input(type = "text", name = "name"),
            tags$input(type = "file", name = "file"),
            tags$button(type = "submit", "Send")
          )
        )
      )),
      headers = html
    )
  }) |>
  POST("/upload", \(req) {
    form <- parse_multipart(req)
    # form$name is a string, form$file a list with filename and data (raw)
    Response(paste("Got", form$file$filename, "from", form$name))
  })
```

## Cookies

`req@cookies`, or `parse_cookies(req)`, returns the cookies the request sent
as a named `list` of strings (empty when there are none), values
percent-decoded.

`set_cookie(response, name, value, ...)` adds a `Set-Cookie` header to a
`Response` and returns it, so calls chain, one per cookie. The value is
percent-encoded, so it may hold any character. Attributes are `max_age`
(seconds; `0` deletes the cookie), `expires` (a `POSIXct` or `Date`), `path`,
`domain`, `secure`, `http_only` and `same_site` (`"Lax"`, the default,
`"Strict"` or `"None"`, which needs `secure = TRUE`).

```r
app <- App() |>
  GET("/login", \(req) {
    Response("Logged in") |>
      set_cookie("session", "abc123", path = "/", http_only = TRUE) |>
      set_cookie("theme", "dark", max_age = 60 * 60 * 24 * 30)
  }) |>
  GET("/me", \(req) {
    cookies <- req@cookies
    if (is.null(cookies$session)) {
      return(Response("Not logged in", 401L))
    }
    Response(paste("Session", cookies$session, "theme", cookies$theme))
  }) |>
  GET("/logout", \(req) {
    Response("Logged out") |>
      set_cookie("session", path = "/", max_age = 0)
  })
```

## Middleware

`middleware()` runs a handler before the routes, in the order added. It takes the
request like any handler and returns a `Response` to answer right away,
`NULL` to go on, or the request, changed, to go on with it (or a promise of
any of these). `path` limits it to a prefix. Middleware only run for requests
that match a route, not static files or 404s.

For a single route, pass a list of them when adding it, e.g.
`GET(path, handler, middleware = list(auth))`: they run after the app's.

`set_local(req, name, value)` stores a value for later middleware and the
handler, which read it from `req@locals`.

```r
app <- App() |>
  GET("/users/me", \(req) Response(req@locals$user)) |>
  middleware(\(req) {
    cat(req@method, req@path, "\n")
    NULL
  }) |>
  middleware(\(req) {
    if (is.na(req@headers["x-token"])) Response("Unauthorized", 401L)
  }, path = "/users") |>
  middleware(\(req) set_local(req, "user", "alice"))
```

## Upload limit

Request bodies are limited to 3 MB by default. Larger requests get a
`413 Content Too Large` reply. Use `max_body()` to change the limit:

```r
app <- App() |>
  max_body(50 * 1024^2) # 50 MB
```

## Static files

`static()` serves files for requests under `/<target>/` that no route matched.
The target is removed from the request path, so `/static/app.css` is read
from `www/app.css`:

```r
app <- App() |>
  static("www", target = "static")
```

Call `static()` once per directory to serve several:

```r
app <- App() |>
  static("www", target = "static") |>
  static("uploads", target = "uploads")
```

Calling it again with the same `target` replaces that target's directory.
When targets are nested, e.g. `"assets"` and `"assets/img"`, the longer one
is matched first.

A request for a directory serves its `index.html`. Directories are never listed.


## Websocket

`websocket()` upgrades requests to `path` (default `/ws`) and runs R
callbacks, each given the client's `Connection` first:
`on_open(ws, req)` with the upgrade request,
`on_message(ws, msg)` with each message, a `character` string for text frames
and a `raw` vector for binary ones, and `on_close(ws)` when the client leaves.
`send(ws, msg)` replies: a string sends a text frame, a `raw` vector a binary
one. It returns `FALSE` if the client is gone.

```r
app <- App() |>
  websocket(
    on_open = \(ws, req) cat("client", ws@id, "connected on", req@path, "\n"),
    on_message = \(ws, msg) send(ws, msg), # echo the message back
    on_close = \(ws) cat("client", ws@id, "disconnected\n")
  )
```

### Topics

`subscribe(ws, topic)` adds a client to one or more topics, and
`unsubscribe(ws, topic)` removes it. Clients are removed from all topics
when they disconnect. `publish(x, topic, msg)` sends to every subscriber,
the sender included, and returns how many clients it reached. `x` can be a
`Connection`, or `req@server` in a route handler:

```r
app <- App() |>
  POST("/announce", \(req) {
    n <- publish(req@server, "chat", rawToChar(req@body))
    Response(paste("sent to", n, "clients"))
  }) |>
  websocket(
    on_open = \(ws, req) subscribe(ws, "chat"),
    on_message = \(ws, msg) publish(ws, "chat", msg)
  )
```

-----------------------

Built with [builder](https://builder.opifex.org)
