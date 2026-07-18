%code requires {
#include "types.h"
#include "ast.h"

typedef struct {
  Type type;
  AST *ast;
} ExprInfo;
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "types.h"
#include "ast.h"

void yyerror(const char *s);
int yylex(void);
int yyparse(void);

int label_counter = 0;
int return_label_counter = 0;

static void emit_symbol_addr(const Symbol *s);
static void emit_load_symbol(const Symbol *s);
static void emit_store_symbol(const Symbol *s);
static void emit_call(const char *name);

static void semantic_error(const char *msg);
static void ensure_condition_type(Type t, const char *ctx);
static Type emit_int_binop(Type left, Type right, const char *op);
static Type emit_cmp_less(Type left, Type right);
static Type emit_cmp_greater(Type left, Type right);
static Type emit_cmp_le(Type left, Type right);
static Type emit_cmp_ge(Type left, Type right);
static Type emit_cmp_eq(Type left, Type right);
static void ensure_algo_call_arity(const char *name, int argc);

static char *current_algo_name = NULL;
static char *last_simple_id = NULL;
static AST *final_ast = NULL;
%}

%union {
  int intval;
  char *str;
  Type type;
  AST *ast;
  ExprInfo exprinfo;
}

%token <str> ID
%token <intval> NUMBER
%token <intval> BOOL

%token BEGIN_ALGO END_ALGO
%token SET RETURN CALL
%token IF ELSE FI
%token DOWHILE DOFORI OD
%token LE GE

%left '=' '<' '>' LE GE
%left '+' '-'
%left '*' '/'
%right UMINUS

%type <exprinfo> expression
%type <intval> if_start else_mark
%type <intval> while_start while_cond

%type <ast> programme
%type <ast> liste_algorithmes
%type <ast> algorithme
%type <ast> params
%type <ast> liste_params
%type <ast> bloc
%type <ast> instruction
%type <ast> suite_if
%type <ast> appel_final
%type <ast> arguments
%type <ast> liste_arguments

%%

programme
    : liste_algorithmes appel_final
      {
          validate_algos_defined();
          final_ast = ast_make_node("PROGRAM", $1, $2);
          $$ = final_ast;
      }
    ;

liste_algorithmes
    : liste_algorithmes algorithme
      {
          $$ = ast_append($1, $2);
      }
    | algorithme
      {
          $$ = $1;
      }
    ;

algorithme
    : BEGIN_ALGO '{' ID '}'
      {
          reset_symbols();
          reset_param_count();
          current_algo_name = $3;
      }
      '{' params '}'
      {
          declare_algo_header($3, current_param_count);

          printf(":algo_%s\n", $3);
          printf("\tconst bp,0\n");
          printf("\tadd bp,sp\n");
      }
      bloc END_ALGO
      {
          AST *name_node = ast_make_leaf($3);
          AST *algo_node = ast_make_node3("ALGO", name_node, $7, $10);
          $$ = algo_node;

          printf(":end_algo_%s\n", $3);

          printf("\tconst bx,0\n");
          printf("\tadd bx,bp\n");
          printf("\tloadw dx,bx\n");

          printf("\tconst bx,0\n");
          printf("\tadd bx,bp\n");
          printf("\tconst ax,2\n");
          printf("\tsub bx,ax\n");
          printf("\tloadw cx,bx\n");

          printf("\tconst sp,0\n");
          printf("\tadd sp,bp\n");
          printf("\tconst ax,%d\n", 2 * (current_param_count + 2));
          printf("\tsub sp,ax\n");

          printf("\tconst bp,0\n");
          printf("\tadd bp,dx\n");
          printf("\tjmp cx\n");

          update_algo_local_count($3, current_local_count());
          $$ = algo_node;
      }
    ;

params
    : liste_params
      {
          $$ = $1;
      }
    |
      {
          $$ = NULL;
      }
    ;

liste_params
    : ID
      {
          char buf[256];
          declare_param($1, T_UNKNOWN);
          inc_param_count();
          snprintf(buf, sizeof(buf), "PARAM:%s", $1);
          $$ = ast_make_leaf(buf);
      }
    | liste_params ',' ID
      {
          char buf[256];
          declare_param($3, T_UNKNOWN);
          inc_param_count();
          snprintf(buf, sizeof(buf), "PARAM:%s", $3);
          $$ = ast_append($1, ast_make_leaf(buf));
      }
    ;

bloc
    :
      {
          $$ = NULL;
      }
    | bloc instruction
      {
          $$ = ast_append($1, $2);
      }
    ;

if_start
    :
      {
          int n = label_counter++;
          push_if_label(n);

          printf("\tpop ax\n");
          printf("\tconst bx,0\n");
          printf("\tconst cx,else%d\n", n);
          printf("\tcmp ax,bx\n");
          printf("\tjmpz cx\n");

          $$ = n;
      }
    ;

else_mark
    :
      {
          int n = peek_if_label();

          printf("\tconst cx,endif%d\n", n);
          printf("\tjmp cx\n");
          printf(":else%d\n", n);

          $$ = n;
      }
    ;

while_start
    :
      {
          int n = label_counter++;
          push_while_label(n);
          printf(":while%d\n", n);
          $$ = n;
      }
    ;

while_cond
    :
      {
          int n = peek_while_label();

          printf("\tpop ax\n");
          printf("\tconst bx,0\n");
          printf("\tconst cx,endwhile%d\n", n);
          printf("\tcmp ax,bx\n");
          printf("\tjmpz cx\n");

          $$ = n;
      }
    ;

instruction
    : RETURN '{' expression '}'
      {
          if (current_algo_name == NULL) {
              semantic_error("RETURN en dehors d'un algorithme");
          }

          set_algo_has_return(current_algo_name);
          set_algo_return_type(current_algo_name, $3.type);

          if (last_simple_id != NULL) {
              int p = get_param_index_of_symbol(last_simple_id);
              if (p >= 0) {
                  set_algo_return_param_index(current_algo_name, p);
              } else {
                  int ap = get_symbol_alias_param_index(last_simple_id);
                  set_algo_return_param_index(current_algo_name, ap);
              }
          } else {
              set_algo_return_param_index(current_algo_name, -1);
          }

          printf("\tpop ax\n");
          printf("\tconst bx,ret_value\n");
          printf("\tstorew ax,bx\n");
          printf("\tconst cx,end_algo_%s\n", current_algo_name);
          printf("\tjmp cx\n");

          $$ = ast_make_node("RETURN", $3.ast, NULL);
          last_simple_id = NULL;
      }
    | SET '{' ID '}'
      {
          int pos = find_symbol($3);

          if (pos == -1) {
              declare_local($3, T_UNKNOWN);
              pos = find_symbol($3);

              if (pos == -1) {
                  fprintf(stderr, "Impossible de creer la variable locale : %s\n", $3);
                  exit(EXIT_FAILURE);
              }

              printf("\tconst ax,0\n");
              printf("\tpush ax\n");
          }
      }
      '{' expression '}'
      {
          int pos = find_symbol($3);
          Type merged;
          char buf[256];
          snprintf(buf, sizeof(buf), "VAR:%s", $3);
          AST *lhs = ast_make_leaf(buf);
          AST *rhs = $7.ast;

          if (pos == -1) {
              fprintf(stderr, "Variable introuvable : %s\n", $3);
              exit(EXIT_FAILURE);
          }

          merged = merge_types(symbols[pos].type, $7.type);
          if (merged == T_ERROR) {
              fprintf(stderr, "Affectation incompatible pour %s (%s <- %s)\n",
                      $3, type_name(symbols[pos].type), type_name($7.type));
              exit(EXIT_FAILURE);
          }

          symbols[pos].type = merged;

          if (last_simple_id != NULL) {
              int p = get_param_index_of_symbol(last_simple_id);
              if (p >= 0) {
                  set_symbol_alias_param_index($3, p);
              } else {
                  int ap = get_symbol_alias_param_index(last_simple_id);
                  set_symbol_alias_param_index($3, ap);
              }
          } else {
              set_symbol_alias_param_index($3, -1);
          }

          emit_store_symbol(&symbols[pos]);
          $$ = ast_make_node("SET", lhs, rhs);
          last_simple_id = NULL;
      }
    | IF '{' expression '}'
      {
          ensure_condition_type($3.type, "IF");
      }
      if_start bloc suite_if
      {
          AST *if_node = ast_make_node("IF", $7, $8);
          if_node->third = $3.ast;
          $$ = if_node;
          last_simple_id = NULL;
      }
    | DOWHILE '{' while_start expression '}'
      {
          ensure_condition_type($4.type, "DOWHILE");
      }
      while_cond bloc OD
      {
          int n = pop_while_label();

          printf("\tconst cx,while%d\n", n);
          printf("\tjmp cx\n");
          printf(":endwhile%d\n", n);

          AST *dw = ast_make_node("DO WHILE", $8, NULL);
          dw->third = $4.ast;
          $$ = dw;
          last_simple_id = NULL;
      }
    | DOFORI '{' ID '}'
      {
          int pos = find_symbol($3);

          if (pos == -1) {
              declare_local($3, T_INT);
              pos = find_symbol($3);

              if (pos == -1) {
                  fprintf(stderr, "Impossible de creer la variable de boucle : %s\n", $3);
                  exit(EXIT_FAILURE);
              }

              printf("\tconst ax,0\n");
              printf("\tpush ax\n");
          } else {
              Type merged = merge_types(symbols[pos].type, T_INT);
              if (merged == T_ERROR) {
                  fprintf(stderr, "Variable de boucle non entiere : %s\n", $3);
                  exit(EXIT_FAILURE);
              }
              symbols[pos].type = T_INT;
          }
      }
      '{' expression '}'
      {
          int pos = find_symbol($3);

          if (!types_compatible(T_INT, $7.type)) {
              semantic_error("Borne initiale de boucle non entiere");
          }

          emit_store_symbol(&symbols[pos]);

          {
              int n = label_counter++;
              push_for_label(n);
              printf(":for%d\n", n);
          }

          emit_load_symbol(&symbols[pos]);
          last_simple_id = NULL;
      }
      '{' expression '}'
      {
          int n = peek_for_label();

          if (!types_compatible(T_INT, $11.type)) {
              semantic_error("Borne finale de boucle non entiere");
          }

          printf("\tpop bx\n");
          printf("\tpop ax\n");
          printf("\tconst cx,endfor%d\n", n);
          printf("\tsless bx,ax\n");
          printf("\tjmpc cx\n");

          last_simple_id = NULL;
      }
      bloc OD
      {
          int n = pop_for_label();
          int pos = find_symbol($3);
          char buf[256];
          AST *range;
          AST *body;

          snprintf(buf, sizeof(buf), "VAR:%s", $3);
          range = ast_make_node("RANGE", $7.ast, $11.ast);
          body = $14;

          emit_load_symbol(&symbols[pos]);

          printf("\tconst ax,1\n");
          printf("\tpush ax\n");

          printf("\tpop bx\n");
          printf("\tpop ax\n");
          printf("\tadd ax,bx\n");
          printf("\tpush ax\n");

          emit_store_symbol(&symbols[pos]);

          printf("\tconst cx,for%d\n", n);
          printf("\tjmp cx\n");
          printf(":endfor%d\n", n);

          $$ = ast_make_node3("DOFORI", ast_make_leaf(buf), range, body);
      }
    | CALL '{' ID '}'
      {
          push_arg_count();
      }
      '{' arguments '}'
      {
          int argc = get_top_arg_count();
          int i;
          AST *call_name = ast_make_leaf($3);

          ensure_algo_exists($3, argc);
          ensure_algo_call_arity($3, argc);

          for (i = 0; i < argc; i++) {
              unify_algo_param_type($3, i, get_top_arg_type(i));
          }

          resolve_algo_return_type_from_params($3);

          pop_arg_count();
          emit_call($3);

          $$ = ast_make_node("CALL", call_name, $7);
          last_simple_id = NULL;
      }
    ;

suite_if
    : ELSE else_mark bloc FI
      {
          int n = pop_if_label();
          printf(":endif%d\n", n);
          $$ = $3;
      }
    | FI
      {
          int n = pop_if_label();
          printf(":else%d\n", n);
          printf(":endif%d\n", n);
          $$ = NULL;
      }
    ;

expression
    : expression '+' expression
      {
          $$.type = emit_int_binop($1.type, $3.type, "add");
          $$.ast = ast_make_node("+", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '-' expression
      {
          $$.type = emit_int_binop($1.type, $3.type, "sub");
          $$.ast = ast_make_node("-", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '*' expression
      {
          $$.type = emit_int_binop($1.type, $3.type, "mul");
          $$.ast = ast_make_node("*", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '/' expression
      {
          $$.type = emit_int_binop($1.type, $3.type, "div");
          $$.ast = ast_make_node("/", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '<' expression
      {
          $$.type = emit_cmp_less($1.type, $3.type);
          $$.ast = ast_make_node("<", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '>' expression
      {
          $$.type = emit_cmp_greater($1.type, $3.type);
          $$.ast = ast_make_node(">", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression LE expression
      {
          $$.type = emit_cmp_le($1.type, $3.type);
          $$.ast = ast_make_node("<=", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression GE expression
      {
          $$.type = emit_cmp_ge($1.type, $3.type);
          $$.ast = ast_make_node(">=", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | expression '=' expression
      {
          $$.type = emit_cmp_eq($1.type, $3.type);
          $$.ast = ast_make_node("=", $1.ast, $3.ast);
          last_simple_id = NULL;
      }
    | '-' expression %prec UMINUS
      {
          if (!types_compatible(T_INT, $2.type)) {
              semantic_error("Moins unaire sur expression non entiere");
              $$.type = T_ERROR;
          } else {
              $$.type = T_INT;
              printf("\tpop ax\n");
              printf("\tconst bx,0\n");
              printf("\tsub bx,ax\n");
              printf("\tpush bx\n");
          }
          $$.ast = ast_make_node("NEG", $2.ast, NULL);
          last_simple_id = NULL;
      }
    | NUMBER
      {
          char buf[32];
          $$.type = T_INT;
          printf("\tconst ax,%d\n", $1);
          printf("\tpush ax\n");
          snprintf(buf, sizeof(buf), "INT:%d", $1);
          $$.ast = ast_make_leaf(buf);
          last_simple_id = NULL;
      }
    | BOOL
      {
          $$.type = T_BOOL;
          printf("\tconst ax,%d\n", $1);
          printf("\tpush ax\n");
          $$.ast = ast_make_leaf($1 ? "BOOL:true" : "BOOL:false");
          last_simple_id = NULL;
      }
    | ID
      {
          int pos = find_symbol($1);
          char buf[256];

          if (pos == -1) {
              fprintf(stderr, "Variable non declaree : %s\n", $1);
              exit(EXIT_FAILURE);
          }

          $$.type = symbols[pos].type;
          emit_load_symbol(&symbols[pos]);
          snprintf(buf, sizeof(buf), "VAR:%s", $1);
          $$.ast = ast_make_leaf(buf);
          last_simple_id = $1;
      }
    | CALL '{' ID '}'
      {
          push_arg_count();
      }
      '{' arguments '}'
      {
          int argc = get_top_arg_count();
          int i;
          Type ret_type;
          AST *name_node = ast_make_leaf($3);

          ensure_algo_exists($3, argc);
          ensure_algo_call_arity($3, argc);

          for (i = 0; i < argc; i++) {
              unify_algo_param_type($3, i, get_top_arg_type(i));
          }

          resolve_algo_return_type_from_params($3);

          pop_arg_count();

          emit_call($3);

          printf("\tconst bx,ret_value\n");
          printf("\tloadw ax,bx\n");
          printf("\tpush ax\n");

          ret_type = get_algo_return_type($3);
          $$.type = ret_type;
          $$.ast = ast_make_node("CALL", name_node, $7);
          last_simple_id = NULL;
      }
    | '(' expression ')'
      {
          $$.type = $2.type;
          $$.ast = $2.ast;
          last_simple_id = NULL;
      }
    ;

appel_final
    : CALL '{' ID '}'
      {
          push_arg_count();
          printf(":main_program\n");
      }
      '{' arguments '}'
      {
          int argc = get_top_arg_count();
          int i;
          Type ret_type;
          AST *call_name = ast_make_leaf($3);

          ensure_algo_exists($3, argc);
          ensure_algo_call_arity($3, argc);

          for (i = 0; i < argc; i++) {
              unify_algo_param_type($3, i, get_top_arg_type(i));
          }

          resolve_algo_return_type_from_params($3);
          validate_algos_defined();

          ret_type = get_algo_return_type($3);
          if (ret_type == T_UNKNOWN || ret_type == T_ERROR) {
              semantic_error("Le CALL final a un type de retour invalide");
          }

          pop_arg_count();

          emit_call($3);

          if (ret_type == T_INT) {
              printf("\tconst bx,ret_value\n");
              printf("\tcallprintfd bx\n");
          } else if (ret_type == T_BOOL) {
              int n = label_counter++;

              printf("\tconst bx,ret_value\n");
              printf("\tloadw ax,bx\n");
              printf("\tconst bx,0\n");
              printf("\tconst cx,bool_false_%d\n", n);
              printf("\tcmp ax,bx\n");
              printf("\tjmpc cx\n");

              printf("\tconst bx,str_true\n");
              printf("\tcallprintfs bx\n");
              printf("\tconst cx,bool_end_%d\n", n);
              printf("\tjmp cx\n");

              printf(":bool_false_%d\n", n);
              printf("\tconst bx,str_false\n");
              printf("\tcallprintfs bx\n");

              printf(":bool_end_%d\n", n);
          } else {
              semantic_error("Type de retour final non pris en charge");
          }

          printf("\tend \n");
          $$ = ast_make_node("CALL FINAL", call_name, $7);
      }
    ;

arguments
    : liste_arguments
      {
          $$ = $1;
      }
    |
      {
          $$ = NULL;
      }
    ;

liste_arguments
    : expression
      {
          record_top_arg_type($1.type);
          inc_top_arg_count();
          $$ = $1.ast;
          last_simple_id = NULL;
      }
    | liste_arguments ',' expression
      {
          record_top_arg_type($3.type);
          inc_top_arg_count();
          $$ = ast_append($1, $3.ast);
          last_simple_id = NULL;
      }
    ;

%%

static void emit_symbol_addr(const Symbol *s) {
  if (s->kind == SYM_LOCAL) {
    printf("\tconst bx,0\n");
    printf("\tadd bx,bp\n");
    printf("\tconst ax,%d\n", 2 * s->offset);
    printf("\tadd bx,ax\n");
  } else {
    int delta = 2 * (current_param_count - s->offset + 2);
    printf("\tconst bx,0\n");
    printf("\tadd bx,bp\n");
    printf("\tconst ax,%d\n", delta);
    printf("\tsub bx,ax\n");
  }
}

static void emit_load_symbol(const Symbol *s) {
  emit_symbol_addr(s);
  printf("\tloadw ax,bx\n");
  printf("\tpush ax\n");
}

static void emit_store_symbol(const Symbol *s) {
  printf("\tpop dx\n");
  emit_symbol_addr(s);
  printf("\tstorew dx,bx\n");
}

static void emit_call(const char *name) {
  int n = return_label_counter++;

  printf("\tconst ax,retcall%d\n", n);
  printf("\tpush ax\n");

  printf("\tconst ax,0\n");
  printf("\tadd ax,bp\n");
  printf("\tpush ax\n");

  printf("\tconst cx,algo_%s\n", name);
  printf("\tjmp cx\n");

  printf(":retcall%d\n", n);
}

static void semantic_error(const char *msg) {
  fprintf(stderr, "%s\n", msg);
  exit(EXIT_FAILURE);
}

static void ensure_condition_type(Type t, const char *ctx) {
  if (t == T_ERROR) {
    fprintf(stderr, "Condition invalide dans %s\n", ctx);
    exit(EXIT_FAILURE);
  }
  if (!types_compatible(T_BOOL, t)) {
    fprintf(stderr, "Condition non booleenne dans %s\n", ctx);
    exit(EXIT_FAILURE);
  }
}

static void ensure_algo_call_arity(const char *name, int argc) {
  int a = find_algo(name);

  if (a == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }

  if (algos[a].param_count != argc) {
    fprintf(stderr,
            "Mauvais nombre d'arguments pour %s : attendu %d, obtenu %d\n",
            name, algos[a].param_count, argc);
    exit(EXIT_FAILURE);
  }
}

static Type emit_int_binop(Type left, Type right, const char *op) {
  if (!types_compatible(T_INT, left) || !types_compatible(T_INT, right)) {
    semantic_error("Operation arithmetique sur type non entier");
    return T_ERROR;
  }

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  if (strcmp(op, "add") == 0) {
    printf("\tadd ax,bx\n");
  } else if (strcmp(op, "sub") == 0) {
    printf("\tsub ax,bx\n");
  } else if (strcmp(op, "mul") == 0) {
    printf("\tmul ax,bx\n");
  } else if (strcmp(op, "div") == 0) {
    printf("\tconst dx,err0\n");
    printf("\tconst cx,0\n");
    printf("\tcmp bx,cx\n");
    printf("\tjmpz dx\n");
    printf("\tdiv ax,bx\n");
  }

  printf("\tpush ax\n");
  return T_INT;
}

static Type emit_cmp_less(Type left, Type right) {
  int n;

  if (!types_compatible(T_INT, left) || !types_compatible(T_INT, right)) {
    semantic_error("Comparaison < sur type non entier");
    return T_ERROR;
  }

  n = label_counter++;

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  printf("\tconst cx,true_lt_%d\n", n);
  printf("\tsless ax,bx\n");
  printf("\tjmpc cx\n");

  printf("\tconst ax,0\n");
  printf("\tpush ax\n");
  printf("\tconst cx,end_lt_%d\n", n);
  printf("\tjmp cx\n");

  printf(":true_lt_%d\n", n);
  printf("\tconst ax,1\n");
  printf("\tpush ax\n");

  printf(":end_lt_%d\n", n);
  return T_BOOL;
}

static Type emit_cmp_greater(Type left, Type right) {
  int n;

  if (!types_compatible(T_INT, left) || !types_compatible(T_INT, right)) {
    semantic_error("Comparaison > sur type non entier");
    return T_ERROR;
  }

  n = label_counter++;

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  printf("\tconst cx,true_gt_%d\n", n);
  printf("\tsless bx,ax\n");
  printf("\tjmpc cx\n");

  printf("\tconst ax,0\n");
  printf("\tpush ax\n");
  printf("\tconst cx,end_gt_%d\n", n);
  printf("\tjmp cx\n");

  printf(":true_gt_%d\n", n);
  printf("\tconst ax,1\n");
  printf("\tpush ax\n");

  printf(":end_gt_%d\n", n);
  return T_BOOL;
}

static Type emit_cmp_le(Type left, Type right) {
  int n;

  if (!types_compatible(T_INT, left) || !types_compatible(T_INT, right)) {
    semantic_error("Comparaison <= sur type non entier");
    return T_ERROR;
  }

  n = label_counter++;

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  printf("\tconst cx,true_le_%d\n", n);
  printf("\tsless ax,bx\n");
  printf("\tjmpc cx\n");
  printf("\tcmp ax,bx\n");
  printf("\tjmpc cx\n");

  printf("\tconst ax,0\n");
  printf("\tpush ax\n");
  printf("\tconst cx,end_le_%d\n", n);
  printf("\tjmp cx\n");

  printf(":true_le_%d\n", n);
  printf("\tconst ax,1\n");
  printf("\tpush ax\n");

  printf(":end_le_%d\n", n);
  return T_BOOL;
}

static Type emit_cmp_ge(Type left, Type right) {
  int n;

  if (!types_compatible(T_INT, left) || !types_compatible(T_INT, right)) {
    semantic_error("Comparaison >= sur type non entier");
    return T_ERROR;
  }

  n = label_counter++;

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  printf("\tconst cx,true_ge_%d\n", n);
  printf("\tsless bx,ax\n");
  printf("\tjmpc cx\n");
  printf("\tcmp ax,bx\n");
  printf("\tjmpc cx\n");

  printf("\tconst ax,0\n");
  printf("\tpush ax\n");
  printf("\tconst cx,end_ge_%d\n", n);
  printf("\tjmp cx\n");

  printf(":true_ge_%d\n", n);
  printf("\tconst ax,1\n");
  printf("\tpush ax\n");

  printf(":end_ge_%d\n", n);
  return T_BOOL;
}

static Type emit_cmp_eq(Type left, Type right) {
  int n;
  Type merged = merge_types(left, right);

  if (merged == T_ERROR) {
    semantic_error("Comparaison = entre types incompatibles");
    return T_ERROR;
  }

  n = label_counter++;

  printf("\tpop bx\n");
  printf("\tpop ax\n");

  printf("\tconst cx,true_eq_%d\n", n);
  printf("\tcmp ax,bx\n");
  printf("\tjmpc cx\n");

  printf("\tconst ax,0\n");
  printf("\tpush ax\n");
  printf("\tconst cx,end_eq_%d\n", n);
  printf("\tjmp cx\n");

  printf(":true_eq_%d\n", n);
  printf("\tconst ax,1\n");
  printf("\tpush ax\n");

  printf(":end_eq_%d\n", n);
  return T_BOOL;
}

void yyerror(const char *s) {
  fprintf(stderr, "Erreur syntaxique : %s\n", s);
}

int main(void) {
  printf("\tconst bp,stack\n");
  printf("\tconst sp,stack\n");
  printf("\tconst cx,main_program\n");
  printf("\tjmp cx\n");

  yyparse();

  if (final_ast != NULL) {
    ast_print_dot(final_ast, "ast.dot");
    ast_free(final_ast);
  }

  printf(":ret_value\n");
  printf("@int 0\n");

  printf(":str_true\n");
  printf("@string \"true\"\n");

  printf(":str_false\n");
  printf("@string \"false\"\n");

  printf(":err0\n");
  printf("\tend \n");

  printf(":stack\n");
  for (int i = 0; i < 256; i++) {
    printf("@int 0\n");
  }
  return 0;
}
