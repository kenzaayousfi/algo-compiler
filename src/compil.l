%{
#include <stdio.h>
#include <stdlib.h>
#include <limits.h>
#include <string.h>
#include <errno.h>
#include "ast.h"
#include "types.h"
#include "compil.tab.h"

static void string_to_int(int *r, const char *s);
static void yytext_copy(char **dest, const char *s);
%}

%option noyywrap

%%

"\\begin{algo}"              { return BEGIN_ALGO; }
"\\end{algo}"                { return END_ALGO; }

"\\SET"                      { return SET; }
"\\RETURN"                   { return RETURN; }
"\\CALL"                     { return CALL; }

"\\IF"                       { return IF; }
"\\ELSE"                     { return ELSE; }
"\\FI"                       { return FI; }

"\\DOWHILE"                  { return DOWHILE; }
"\\DOFORI"                   { return DOFORI; }
"\\OD"                       { return OD; }

"{"                          { return '{'; }
"}"                          { return '}'; }
","                          { return ','; }
"("                          { return '('; }
")"                          { return ')'; }

"<="                         { return LE; }
">="                         { return GE; }
"<"                          { return '<'; }
">"                          { return '>'; }
"="                          { return '='; }

"+"                          { return '+'; }
"-"                          { return '-'; }
"*"                          { return '*'; }
"/"                          { return '/'; }

"true"                       { yylval.intval = 1; return BOOL; }
"false"                      { yylval.intval = 0; return BOOL; }

0|[1-9][0-9]*                {
                                string_to_int(&yylval.intval, yytext);
                                return NUMBER;
                             }

[a-zA-Z_][a-zA-Z0-9_]*       {
                                yytext_copy(&yylval.str, yytext);
                                return ID;
                             }

[[:blank:]\r\n]+             { /* ignorer */ }

.                            {
                                fprintf(stderr, "Caractere invalide : '%s'\n", yytext);
                                exit(EXIT_FAILURE);
                             }

%%

static void string_to_int(int *r, const char *s) {
  char *p;
  long v;

  errno = 0;
  v = strtol(s, &p, 10);

  if ((*p != '\0')
      || (errno == ERANGE && (v == LONG_MIN || v == LONG_MAX))
      || (v < INT_MIN || v > INT_MAX)) {
    fprintf(stderr, "Erreur conversion entier : %s\n", s);
    exit(EXIT_FAILURE);
  }

  *r = (int) v;
}

static void yytext_copy(char **dest, const char *s) {
  char *copy = malloc(strlen(s) + 1);

  if (copy == NULL) {
    fprintf(stderr, "Probleme allocation memoire.\n");
    exit(EXIT_FAILURE);
  }

  strcpy(copy, s);
  *dest = copy;
}
