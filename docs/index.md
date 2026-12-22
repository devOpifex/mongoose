# mongoose

mongoose is an HTTP and websocket server for R, built on the
[mongoose](https://github.com/cesanta/mongoose) C library. You declare
routes, add middleware, static files or websockets, and `run()` it.

<a class="pb-button" href="0-get-started.md">Get started</a>

## Install

```r
# install.packages("pak")
pak::pak("devOpifex/mongoose")
```

## A first server

```r
library(mongoose)

app <- App() |>
  GET("/", \(req) Response("Hello from R!")) |>
  GET("/users/:id", \(req) Response(paste("User", req@params$id)))

run(app, port = 3000L)
```

Open http://127.0.0.1:3000/users/42. `run()` blocks until you press Ctrl+C.

## Next

- [Get started](0-get-started.md): build and test a first app.
- [Guide](1-guide/): routing, requests, responses, middleware, websockets and more.
- [Examples](2-examples/): complete apps you can copy.
- [Reference](reference/index.html): every exported function.
