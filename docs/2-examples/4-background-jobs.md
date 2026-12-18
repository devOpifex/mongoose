# Background jobs

A slow report computed in mirai daemons. While reports run, the server
keeps answering `/health` at once. Install the async packages with
`install.packages(c("mirai", "promises", "later"))`.

```r
library(mongoose)
library(mirai)

daemons(2)

# Stands in for real work: a slow simulation
report <- function(n) {
  Sys.sleep(3)
  x <- rnorm(n)
  sprintf("n = %d, mean = %.3f, sd = %.3f", n, mean(x), sd(x))
}

routes <- Routes() |>
  GET("/health", \(req) Response("ok")) |>
  GET("/report/:n", \(req) {
    n <- suppressWarnings(as.integer(req@params$n))
    if (is.na(n) || n < 1L) {
      return(Response("n must be a positive integer", 400L))
    }
    # the daemon gets report() and n explicitly: it cannot see our globals
    m <- mirai(report(n), report = report, n = n)
    promises::then(m, \(x) Response(x))
  })

app <- App(routes = routes) |>
  on_stop(\() daemons(0))

run(app, port = 3000L)
```

## Try it

Start two reports in the background, then check health straight away:

```sh
curl http://127.0.0.1:3000/report/1000 &
curl http://127.0.0.1:3000/report/5000 &
curl http://127.0.0.1:3000/health
# ok                                   (at once)
# n = 1000, mean = 0.012, sd = 0.998   (after 3 seconds)
# n = 5000, mean = -0.004, sd = 1.006  (after 3 seconds)
```

With two daemons, both reports run at the same time. A third would wait
for a free daemon, while `/health` still answers at once. Ctrl+C stops the
server, then `on_stop()` shuts the daemons down.

See also: [Async](../1-guide/8-async.md), [Server](../1-guide/9-server.md).
