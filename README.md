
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

routes <- Routes() |>
  get("/hello", \(req) "Hello from R!") |>
  post("/echo", \(req) req$body) |>
  get("/whoami", \(req) {
    paste("You sent", req$method, req$path, "with query", req$query)
  }) |>
  get("/json", \(req) {
    list(
      status = 201L,
      headers = c("Content-Type" = "application/json"),
      body = '{"ok":true}'
    )
  }) |>
  get("/bytes", \(req) as.raw(c(0x48, 0x69, 0x0a))) |>
  get("/users/:id", \(req) paste("User", req$params$id)) |>
  get("/error", \(req) stop("boom"))

app <- App(routes = routes)

run(app, port = 3000L)
```

`run()` blocks until you press Ctrl+C.

## Static files

`static()` serves files for requests under `/<target>/` that no route matched.
The full request path is looked up under the directory, so
`/static/app.css` is read from `www/static/app.css`:

```r
app <- App(routes = routes) |>
  static("www", target = "static")
```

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
app <- App(routes = routes) |>
  websocket(
    on_open = \(ws, req) message("websocket ", ws@id, " open on ", req$path),
    on_message = \(ws, msg) send(ws, msg), # echo
    on_close = \(ws) message("websocket ", ws@id, " closed")
  )
```

A `Connection` holds the client's id, so it can be kept, e.g. to broadcast:

```r
clients <- new.env()

app <- App(routes = routes) |>
  websocket(
    on_open = \(ws, req) assign(format(ws@id), ws, envir = clients),
    on_message = \(ws, msg) for (client in as.list(clients)) send(client, msg),
    on_close = \(ws) rm(list = format(ws@id), envir = clients)
  )
```

-----------------------

Built with [builder](https://builder.opifex.org)
