#include <stdlib.h>
#include "handler.h"
#include <R.h>

// built in run() from the R S7 object:
// list(routes, static, websocket, max_body, not_found)
static app_t app_from_sexp(SEXP x) {
  SEXP routes = VECTOR_ELT(x, 0);
  SEXP statics = VECTOR_ELT(x, 1);
  SEXP ws = VECTOR_ELT(x, 2);
  SEXP methods = VECTOR_ELT(routes, 0);
  SEXP paths = VECTOR_ELT(routes, 1);
  SEXP handlers = VECTOR_ELT(routes, 2);
  SEXP n_params = VECTOR_ELT(routes, 3);

  app_t app = {
    .n_routes = Rf_length(methods),
    .max_body = (size_t) Rf_asReal(VECTOR_ELT(x, 3)),
    .not_found = VECTOR_ELT(x, 4),
  };
  app.routes = calloc(app.n_routes > 0 ? app.n_routes : 1, sizeof(route_t));
  for (int i = 0; i < app.n_routes; i++) {
    app.routes[i].method = CHAR(STRING_ELT(methods, i));
    app.routes[i].path = CHAR(STRING_ELT(paths, i));
    app.routes[i].handler = VECTOR_ELT(handlers, i);
    app.routes[i].n_params = INTEGER(n_params)[i];
  }
  // list(root_dir = chr, target = chr), parallel, built by flatten_static()
  SEXP roots = VECTOR_ELT(statics, 0);
  SEXP targets = VECTOR_ELT(statics, 1);
  app.n_statics = Rf_length(roots);
  app.statics = calloc(app.n_statics > 0 ? app.n_statics : 1, sizeof(static_t));
  for (int i = 0; i < app.n_statics; i++) {
    app.statics[i].root_dir = CHAR(STRING_ELT(roots, i));
    app.statics[i].target = CHAR(STRING_ELT(targets, i));
  }
  // list(path, on_open, on_message, on_close); kept alive by the extptr's protected app
  if (Rf_length(ws) == 4) {
    app.websocket.path = CHAR(STRING_ELT(VECTOR_ELT(ws, 0), 0));
    app.websocket.on_open = VECTOR_ELT(ws, 1);
    app.websocket.on_message = VECTOR_ELT(ws, 2);
    app.websocket.on_close = VECTOR_ELT(ws, 3);
  }
  return app;
}

static void free_server(server_t *srv) {
  srv->stopping = 1;       // mg_mgr_free fires MG_EV_CLOSE: skip on_close
  mg_mgr_free(&srv->mgr);  // closes sockets: frees the port
  free(srv->app.routes);
  free(srv->app.statics);
  free(srv);
}

static server_t *get_server(SEXP ptr) {
  if (TYPEOF(ptr) != EXTPTRSXP) {
    Rf_error("expected an external pointer to a mongoose server");
  }
  return (server_t *) R_ExternalPtrAddr(ptr);
}

static void finalize_server(SEXP ptr) {
  server_t *srv = (server_t *) R_ExternalPtrAddr(ptr);
  if (srv == NULL) {
    return;
  }
  free_server(srv);
  R_ClearExternalPtr(ptr);
}

SEXP start_(SEXP url, SEXP app) {
  if (!Rf_isString(url) || Rf_length(url) != 1) {
    Rf_error("`url` must be a single string");
  }

  server_t *srv = calloc(1, sizeof(server_t));
  if (srv == NULL) {
    Rf_error("failed to allocate mongoose server");
  }
  srv->app = app_from_sexp(app);
  mg_mgr_init(&srv->mgr);

  if (mg_http_listen(&srv->mgr, CHAR(STRING_ELT(url, 0)), ev_handler, srv) == NULL) {
    free_server(srv);
    Rf_error("failed to listen on %s", CHAR(STRING_ELT(url, 0)));
  }

  // we don't want R to free that while server runs
  SEXP ptr = PROTECT(R_MakeExternalPtr(srv, R_NilValue, app));
  R_RegisterCFinalizerEx(ptr, finalize_server, TRUE);
  srv->self = ptr;
  UNPROTECT(1);
  return ptr;
}

SEXP poll_(SEXP ptr, SEXP ms) {
  server_t *srv = get_server(ptr);
  if (srv == NULL) {
    Rf_error("server is stopped");
  }
  // A pending reply is sent from R (a promise callback, run by later after
  // this returns): wait less on sockets so it goes out sooner.
  int wait = Rf_asInteger(ms);
  if (has_deferred(srv) && wait > 5) wait = 5;
  mg_mgr_poll(&srv->mgr, wait);
  // R only checks for Ctrl+C every ~1000 evaluations (~100s at 100ms/poll).
  // safe to jump from here: nothing is held, and run()'s on.exit calls stop_.
  R_CheckUserInterrupt();
  return R_NilValue;
}

SEXP stop_(SEXP ptr) {
  get_server(ptr);
  finalize_server(ptr);
  return R_NilValue;
}

// Queue a websocket frame for connection `id`: text for a string, binary for
// raw. TRUE if queued, FALSE if no such open websocket (client left).
// mongoose flushes it on the next poll.
SEXP ws_send_(SEXP ptr, SEXP id, SEXP data) {
  server_t *srv = get_server(ptr);
  if (srv == NULL) {
    Rf_error("server is stopped");
  }
  if (TYPEOF(data) != RAWSXP && (!Rf_isString(data) || Rf_length(data) != 1)) {
    Rf_error("`message` must be a single string or a raw vector");
  }
  unsigned long want = (unsigned long) Rf_asReal(id);
  for (struct mg_connection *c = srv->mgr.conns; c != NULL; c = c->next) {
    if (c->id != want || !c->is_websocket || c->is_closing) continue;
    if (TYPEOF(data) == RAWSXP) {
      mg_ws_send(c, RAW(data), (size_t) XLENGTH(data), WEBSOCKET_OP_BINARY);
    } else {
      SEXP s = STRING_ELT(data, 0);  // UTF-8: send() calls enc2utf8
      mg_ws_send(c, CHAR(s), (size_t) LENGTH(s), WEBSOCKET_OP_TEXT);
    }
    return Rf_ScalarLogical(TRUE);
  }
  return Rf_ScalarLogical(FALSE);
}

// TRUE if `id` is an open websocket: subscribe() checks it so a client that
// already left (its on_close cleanup has run) is never added to a topic.
SEXP ws_open_(SEXP ptr, SEXP id) {
  server_t *srv = get_server(ptr);
  if (srv == NULL) {
    return Rf_ScalarLogical(FALSE);
  }
  unsigned long want = (unsigned long) Rf_asReal(id);
  for (struct mg_connection *c = srv->mgr.conns; c != NULL; c = c->next) {
    if (c->id == want) {
      return Rf_ScalarLogical(c->is_websocket && !c->is_closing);
    }
  }
  return Rf_ScalarLogical(FALSE);
}
