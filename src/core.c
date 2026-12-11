#include <stdlib.h>
#include "handler.h"
#include <R.h>

// routes = list(method = <chr>, path = <chr>, handler = <list of fn>), built
// by flatten_routes() from already-validated S7 objects: no re-checking here.
static app_t app_from_sexp(SEXP routes) {
  SEXP methods = VECTOR_ELT(routes, 0);
  SEXP paths = VECTOR_ELT(routes, 1);
  SEXP handlers = VECTOR_ELT(routes, 2);

  app_t app = {.n_routes = Rf_length(methods)};
  app.routes = calloc(app.n_routes > 0 ? app.n_routes : 1, sizeof(route_t));
  for (int i = 0; i < app.n_routes; i++) {
    app.routes[i].method = CHAR(STRING_ELT(methods, i));
    app.routes[i].path = CHAR(STRING_ELT(paths, i));
    app.routes[i].handler = VECTOR_ELT(handlers, i);
  }
  return app;
}

static void free_server(server_t *srv) {
  mg_mgr_free(&srv->mgr);  // closes sockets: frees the port
  free(srv->app.routes);
  free(srv);
}

// Fetch the server behind an external pointer, NULL if already stopped
static server_t *get_server(SEXP ptr) {
  if (TYPEOF(ptr) != EXTPTRSXP) {
    Rf_error("expected an external pointer to a mongoose server");
  }
  return (server_t *) R_ExternalPtrAddr(ptr);
}

// Finalizer and stop_: free the server, clear the pointer; safe to repeat
static void finalize_server(SEXP ptr) {
  server_t *srv = (server_t *) R_ExternalPtrAddr(ptr);
  if (srv == NULL) {
    return;
  }
  free_server(srv);
  R_ClearExternalPtr(ptr);
}

SEXP start_(SEXP url, SEXP routes) {
  if (!Rf_isString(url) || Rf_length(url) != 1) {
    Rf_error("`url` must be a single string");
  }

  server_t *srv = calloc(1, sizeof(server_t));
  if (srv == NULL) {
    Rf_error("failed to allocate mongoose server");
  }
  srv->app = app_from_sexp(routes);
  mg_mgr_init(&srv->mgr);

  if (mg_http_listen(&srv->mgr, CHAR(STRING_ELT(url, 0)), ev_handler, srv) == NULL) {
    free_server(srv);
    Rf_error("failed to listen on %s", CHAR(STRING_ELT(url, 0)));
  }

  // protected slot = routes: keeps the handlers and CHAR() strings alive
  SEXP ptr = PROTECT(R_MakeExternalPtr(srv, R_NilValue, routes));
  R_RegisterCFinalizerEx(ptr, finalize_server, TRUE);
  UNPROTECT(1);
  return ptr;
}

SEXP poll_(SEXP ptr, SEXP ms) {
  server_t *srv = get_server(ptr);
  if (srv == NULL) {
    Rf_error("server is stopped");
  }
  mg_mgr_poll(&srv->mgr, Rf_asInteger(ms));
  // R only checks for Ctrl+C every ~1000 evaluations (~100s at 100ms/poll).
  // Safe to jump from here: nothing is held, and run()'s on.exit calls stop_.
  R_CheckUserInterrupt();
  return R_NilValue;
}

SEXP stop_(SEXP ptr) {
  get_server(ptr);
  finalize_server(ptr);
  return R_NilValue;
}
