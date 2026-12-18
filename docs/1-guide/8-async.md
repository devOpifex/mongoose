# Async

R runs one thing at a time. A handler that takes two seconds holds up every
other request for two seconds. To avoid that, a handler can return a
promise instead of a `Response`: the server goes on answering other
requests and sends the reply when the promise resolves.

A handler, or a middleware, may return anything `promises::is.promising()`
accepts, such as a `mirai::mirai()` or the result of a `coro::async()`
function. The promise must resolve to a `Response`.

Install `promises` and `later`: the server runs `later` callbacks on each
turn of its loop, which is where promises send their replies.

```r
install.packages(c("promises", "later", "mirai"))
```

## With mirai

`mirai()` evaluates an expression in a background process, a daemon. Start
the daemons before `run()`, and stop them in `on_stop()`.

```r
library(mongoose)
library(mirai)

daemons(4)

routes <- Routes() |>
  GET("/slow", \(req) {
    # runs in a daemon; the server keeps answering other requests
    m <- mirai({
      Sys.sleep(2)
      "done after 2 seconds"
    })
    promises::then(m, \(x) Response(x))
  }) |>
  GET("/fast", \(req) Response("fast"))

app <- App(routes = routes) |>
  on_stop(\() daemons(0))

run(app, port = 3000L)
```

The daemon returns a plain value, and `promises::then()` turns it into a
`Response` back in the main process. A daemon does not see your global
variables: pass what it needs, e.g. `mirai(slow_sum(n), n = 10)`.

## With coro

`coro::async()` lets you write the same thing top to bottom, with
`await()`:

```r
library(mongoose)
library(mirai)
library(coro)

daemons(4)

routes <- Routes() |>
  GET("/slow", async(\(req) {
    x <- await(mirai({ Sys.sleep(2); 42 }))
    Response(paste("The answer is", x))
  }))

app <- App(routes = routes) |>
  on_stop(\() daemons(0))

run(app, port = 3000L)
```

## Errors

A promise that rejects, or resolves to anything other than a `Response`,
gets a `500 Internal Server Error`, and the error is printed to stderr.

See also: [Route](../reference/Route.html),
[on_stop](../reference/on_stop.html), and the
[background jobs example](../2-examples/4-background-jobs.md).
