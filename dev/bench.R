# Rough local benchmark: mongoose vs httpuv on one trivial route.
#
#   make install       (load_all() builds C without optimisation)
#   Rscript dev/bench.R
#
# The client is R (curl multi), so treat the numbers as a brief idea only.

start_mongoose <- function(port) {
  callr::r_bg(
    function(port) {
      library(mongoose)
      routes <- Routes() |> get("/hello", \(req) "Hello from R!")
      run(
        App(routes = Router(base_path = "/api", routes = routes)),
        port = port
      )
    },
    args = list(port = port)
  )
}

start_httpuv <- function(port) {
  callr::r_bg(
    function(port) {
      httpuv::runServer(
        "127.0.0.1",
        port,
        list(call = function(req) {
          if (req$REQUEST_METHOD == "GET" && req$PATH_INFO == "/api/hello") {
            list(
              status = 200L,
              headers = list("Content-Type" = "text/plain"),
              body = "Hello from R!"
            )
          } else {
            list(
              status = 404L,
              headers = list("Content-Type" = "text/plain"),
              body = "Not found"
            )
          }
        })
      )
    },
    args = list(port = port)
  )
}

wait_for <- function(url, tries = 50) {
  for (i in seq_len(tries)) {
    ok <- tryCatch(
      curl::curl_fetch_memory(url)$status_code == 200L,
      error = \(e) FALSE
    )
    if (ok) {
      return(invisible(TRUE))
    }
    Sys.sleep(0.1)
  }
  stop("server at ", url, " never came up")
}

# Requests are queued and run in batches of `every`, printing a running
# summary after each batch so long runs show progress
hammer <- function(
  url,
  n = 100L,
  concurrency = 50L,
  every = 500000L,
  label = url,
  quiet = FALSE
) {
  pool <- curl::new_pool(total_con = concurrency, host_con = concurrency)
  ok <- 0L
  done <- 0L
  elapsed <- 0
  while (done < n) {
    batch <- min(every, n - done)
    elapsed <- elapsed +
      system.time({
        for (i in seq_len(batch)) {
          curl::curl_fetch_multi(
            url,
            pool = pool,
            done = \(res) ok <<- ok + (res$status_code == 200L),
            fail = \(e) NULL
          )
        }
        curl::multi_run(pool = pool)
      })[["elapsed"]]
    done <- done + batch
    if (!quiet && done < n) {
      cat(
        sprintf(
          "  %-9s %d/%d sent, %d ok, %.0f req/s so far\n",
          label,
          done,
          n,
          ok,
          done / elapsed
        ),
        file = stdout()
      )
    }
  }
  c(requests = n, ok = ok, seconds = elapsed, req_per_sec = round(n / elapsed))
}

servers <- list(mongoose = start_mongoose(3001L), httpuv = start_httpuv(3002L))

urls <- c(
  mongoose = "http://127.0.0.1:3001/api/hello",
  httpuv = "http://127.0.0.1:3002/api/hello"
)
invisible(lapply(urls, wait_for))
invisible(lapply(urls, hammer, n = 100L, quiet = TRUE)) # warm up

results <- Map(\(url, label) hammer(url, label = label), urls, names(urls))
for (name in names(results)) {
  r <- results[[name]]
  cat(
    sprintf(
      "%-9s %6d req/s  (%d/%d ok in %.2fs)\n",
      name,
      r[["req_per_sec"]],
      r[["ok"]],
      r[["requests"]],
      r[["seconds"]]
    ),
    file = stdout()
  )
}

invisible(lapply(servers, \(s) s$kill()))
