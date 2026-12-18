# Get started

This page builds a small app, runs it and talks to it with `curl`.

## Install

```r
# install.packages("pak")
pak::pak("devOpifex/mongoose")
```

## Declare routes

Start from an empty `Routes()` and pipe it through one function per HTTP
method. Each route has a path and a handler: a function that takes the
request and returns a `Response`.

```r
library(mongoose)

routes <- Routes() |>
  GET("/hello", \(req) Response("Hello from R!")) |>
  POST("/echo", \(req) Response(req@body))
```

## Build the app

An `App` holds the routes, and everything else you add later: middleware,
static files, a websocket.

```r
app <- App(routes = routes)
```

## Run it

```r
run(app, port = 3000L)
```

`run()` listens on `127.0.0.1` and port `8000` by default, prints
`Listening on http://127.0.0.1:3000` and blocks.

## Talk to it

From another terminal:

```sh
curl http://127.0.0.1:3000/hello
# Hello from R!

curl -d 'hi' http://127.0.0.1:3000/echo
# hi

curl -i http://127.0.0.1:3000/nope
# HTTP/1.1 404 Not Found
```

## Stop it

Press Ctrl+C in the R session. The server closes its connections and frees
the port.

## The four objects

- `Routes`: the list of routes, built with `GET()`, `POST()` and friends.
- `App`: the routes plus middleware, static files, websocket and settings.
- `Request`: what each handler receives, read with `@`.
- `Response`: what each handler returns.

The [Guide](1-guide/) covers each in turn.
