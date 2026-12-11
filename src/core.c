#include <stdlib.h>
#include <R.h>
#include <Rinternals.h>
#include "mongoose.h"
#include "handler.h"

// Fetch the manager behind an external pointer, NULL if already stopped
static struct mg_mgr *get_mgr(SEXP ptr) {
  if (TYPEOF(ptr) != EXTPTRSXP) {
    Rf_error("expected an external pointer to a mongoose manager");
  }
  return (struct mg_mgr *) R_ExternalPtrAddr(ptr);
}

// Free the manager and clear the pointer; safe to call more than once
static void free_mgr(SEXP ptr) {
  struct mg_mgr *mgr = (struct mg_mgr *) R_ExternalPtrAddr(ptr);
  if (mgr == NULL) {
    return;
  }
  mg_mgr_free(mgr);
  free(mgr);
  R_ClearExternalPtr(ptr);
}

SEXP start_(SEXP url) {
  if (!Rf_isString(url) || Rf_length(url) != 1) {
    Rf_error("`url` must be a single string");
  }

  struct mg_mgr *mgr = calloc(1, sizeof(struct mg_mgr));
  if (mgr == NULL) {
    Rf_error("failed to allocate mongoose manager");
  }
  mg_mgr_init(mgr);

  if (mg_http_listen(mgr, CHAR(STRING_ELT(url, 0)), ev_handler, NULL) == NULL) {
    mg_mgr_free(mgr);
    free(mgr);
    Rf_error("failed to listen on %s", CHAR(STRING_ELT(url, 0)));
  }

  SEXP ptr = PROTECT(R_MakeExternalPtr(mgr, R_NilValue, R_NilValue));
  R_RegisterCFinalizerEx(ptr, free_mgr, TRUE);
  UNPROTECT(1);
  return ptr;
}

SEXP poll_(SEXP ptr, SEXP ms) {
  struct mg_mgr *mgr = get_mgr(ptr);
  if (mgr == NULL) {
    Rf_error("server is stopped");
  }
  mg_mgr_poll(mgr, Rf_asInteger(ms));
  // R only checks for Ctrl+C every ~1000 evaluations (~100s at 100ms/poll).
  // Safe to jump from here: nothing is held, and run()'s on.exit calls stop_.
  R_CheckUserInterrupt();
  return R_NilValue;
}

SEXP stop_(SEXP ptr) {
  get_mgr(ptr);
  free_mgr(ptr);
  return R_NilValue;
}
