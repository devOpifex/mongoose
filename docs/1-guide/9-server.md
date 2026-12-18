# Server

## Host and port

```r
run(app, host = "127.0.0.1", port = 8000L)
```

These are the defaults. `127.0.0.1` only accepts connections from the same
machine. Use `host = "0.0.0.0"` to listen on every network interface, e.g.
in a container.

`run()` blocks until you press Ctrl+C, or until an error stops it.

## Body size

Request bodies are limited to 3 MB. A request whose `Content-Length` is
larger gets a `413 Content Too Large` reply before its body is read; a
chunked upload or websocket message that grows past the limit has its
connection closed.

```r
app <- App(routes = routes) |>
  max_body(50 * 1024^2) # 50 MB
```

## Cleaning up

`on_stop()` sets a function to run when the server stops: close a database
connection, stop `mirai::daemons()`, remove temporary files. It runs after
the server has closed its connections and freed the port, whether `run()`
ends on Ctrl+C or on an error. Calling `on_stop()` again replaces the
function.

```r
con <- DBI::dbConnect(RSQLite::SQLite(), "app.sqlite")

app <- App(routes = routes) |>
  on_stop(\() DBI::dbDisconnect(con))
```

See also: [run](../reference/run.html), [max_body](../reference/max_body.html),
[on_stop](../reference/on_stop.html), [App](../reference/App.html).
