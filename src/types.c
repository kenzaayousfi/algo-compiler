#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "types.h"

Symbol symbols[MAX_SYMBOLS];
int symbol_count = 0;

static int next_param_offset = 1;
static int next_local_offset = 1;

Algo algos[MAX_ALGOS];
int algo_count = 0;

int current_param_count = 0;

static int if_stack[MAX_IFS];
static int if_top = 0;

static int while_stack[MAX_WHILES];
static int while_top = 0;

static int for_stack[MAX_FORS];
static int for_top = 0;

static int arg_count_stack[MAX_CALLS];
static Type arg_type_stack[MAX_CALLS][MAX_PARAMS];
static int arg_count_top = 0;

static void fail_msg(const char *msg) {
  fprintf(stderr, "%s\n", msg);
  exit(EXIT_FAILURE);
}

static char *xstrdup_or_die(const char *s) {
  char *copy = strdup(s);
  if (copy == NULL) {
    fail_msg("Erreur memoire");
  }
  return copy;
}

static int find_symbol_index(const char *name) {
  for (int i = 0; i < symbol_count; i++) {
    if (strcmp(symbols[i].name, name) == 0) {
      return i;
    }
  }
  return -1;
}

static int find_algo_index(const char *name) {
  for (int i = 0; i < algo_count; i++) {
    if (strcmp(algos[i].name, name) == 0) {
      return i;
    }
  }
  return -1;
}

static void check_symbol_capacity(void) {
  if (symbol_count >= MAX_SYMBOLS) {
    fail_msg("Table des symboles pleine");
  }
}

static void check_algo_capacity(void) {
  if (algo_count >= MAX_ALGOS) {
    fail_msg("Table des algorithmes pleine");
  }
}

static void declare_symbol(const char *name, Type type, SymKind kind,
    int *next_offset) {
  if (find_symbol_index(name) != -1) {
    fprintf(stderr, "Double declaration : %s\n", name);
    exit(EXIT_FAILURE);
  }
  check_symbol_capacity();
  symbols[symbol_count].name = xstrdup_or_die(name);
  symbols[symbol_count].type = type;
  symbols[symbol_count].offset = (*next_offset)++;
  symbols[symbol_count].kind = kind;
  symbols[symbol_count].alias_param_index = -1;
  symbol_count++;
}

static void push_label(int *stack, int *top, int max, int value,
    const char *name) {
  if (*top >= max) {
    fprintf(stderr, "Pile %s pleine\n", name);
    exit(EXIT_FAILURE);
  }
  stack[(*top)++] = value;
}

static int pop_label(int *stack, int *top, const char *name) {
  if (*top <= 0) {
    fprintf(stderr, "Pile %s vide\n", name);
    exit(EXIT_FAILURE);
  }
  return stack[--(*top)];
}

static int peek_label(const int *stack, int top, const char *name) {
  if (top <= 0) {
    fprintf(stderr, "Pile %s vide\n", name);
    exit(EXIT_FAILURE);
  }
  return stack[top - 1];
}

const char *type_name(Type t) {
  switch (t) {
    case T_UNKNOWN:
      return "unknown";
    case T_INT:
      return "int";
    case T_BOOL:
      return "bool";
    case T_ERROR:
      return "error";
    default:
      return "invalid";
  }
}

int types_compatible(Type expected, Type actual) {
  if (expected == T_ERROR || actual == T_ERROR) {
    return 0;
  }
  if (expected == T_UNKNOWN || actual == T_UNKNOWN) {
    return 1;
  }
  return expected == actual;
}

Type merge_types(Type a, Type b) {
  if (a == T_ERROR || b == T_ERROR) {
    return T_ERROR;
  }
  if (a == T_UNKNOWN) {
    return b;
  }
  if (b == T_UNKNOWN) {
    return a;
  }
  if (a == b) {
    return a;
  }
  return T_ERROR;
}

void reset_symbols(void) {
  symbol_count = 0;
  next_param_offset = 1;
  next_local_offset = 1;
}

int find_symbol(const char *name) {
  return find_symbol_index(name);
}

void declare_param(const char *name, Type type) {
  declare_symbol(name, type, SYM_PARAM, &next_param_offset);
}

void declare_local(const char *name, Type type) {
  declare_symbol(name, type, SYM_LOCAL, &next_local_offset);
}

int current_local_count(void) {
  return next_local_offset - 1;
}

int ensure_algo_exists(const char *name, int param_count) {
  int i = find_algo_index(name);
  if (i != -1) {
    if (algos[i].param_count != param_count) {
      fprintf(stderr,
          "Mauvais nombre de parametres pour %s : attendu %d, obtenu %d\n",
          name, algos[i].param_count, param_count);
      exit(EXIT_FAILURE);
    }
    return i;
  }
  check_algo_capacity();
  algos[algo_count].name = xstrdup_or_die(name);
  algos[algo_count].param_count = param_count;
  for (int j = 0; j < MAX_PARAMS; j++) {
    algos[algo_count].param_types[j] = T_UNKNOWN;
  }
  algos[algo_count].local_count = 0;
  algos[algo_count].return_type = T_UNKNOWN;
  algos[algo_count].is_defined = 0;
  algos[algo_count].has_return = 0;
  algos[algo_count].return_param_index = -1;
  algo_count++;
  return algo_count - 1;
}

int declare_algo_header(const char *name, int param_count) {
  int i = ensure_algo_exists(name, param_count);
  if (algos[i].is_defined) {
    fprintf(stderr, "Algorithme deja defini : %s\n", name);
    exit(EXIT_FAILURE);
  }
  for (int p = 0; p < param_count; p++) {
    int sym_index = -1;
    Type merged;
    for (int k = 0; k < symbol_count; k++) {
      if (symbols[k].kind == SYM_PARAM && symbols[k].offset == p + 1) {
        sym_index = k;
        break;
      }
    }
    if (sym_index == -1) {
      fail_msg("Parametre introuvable");
    }
    merged = merge_types(algos[i].param_types[p], symbols[sym_index].type);
    if (merged == T_ERROR) {
      fprintf(stderr, "Type incompatible pour le parametre %d de %s\n",
          p + 1, name);
      exit(EXIT_FAILURE);
    }
    algos[i].param_types[p] = merged;
  }
  algos[i].is_defined = 1;
  return i;
}

void update_algo_local_count(const char *name, int local_count) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme introuvable pour mise a jour : %s\n", name);
    exit(EXIT_FAILURE);
  }
  algos[i].local_count = local_count;
}

int find_algo(const char *name) {
  return find_algo_index(name);
}

void set_algo_return_type(const char *name, Type type) {
  int i = find_algo_index(name);
  Type merged;
  if (i == -1) {
    fprintf(stderr, "Algorithme introuvable pour type de retour : %s\n", name);
    exit(EXIT_FAILURE);
  }
  merged = merge_types(algos[i].return_type, type);
  if (merged == T_ERROR) {
    fprintf(stderr,
        "Types de retour incompatibles pour %s (%s vs %s)\n",
        name, type_name(algos[i].return_type), type_name(type));
    exit(EXIT_FAILURE);
  }
  algos[i].return_type = merged;
}

Type get_algo_return_type(const char *name) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  return algos[i].return_type;
}

void validate_algos_defined(void) {
  for (int i = 0; i < algo_count; i++) {
    if (!algos[i].is_defined) {
      fprintf(stderr, "Algorithme appele mais non defini : %s\n",
          algos[i].name);
      exit(EXIT_FAILURE);
    }
    if (!algos[i].has_return) {
      fprintf(stderr, "Algorithme sans RETURN : %s\n",
          algos[i].name);
      exit(EXIT_FAILURE);
    }
    if (algos[i].return_type == T_UNKNOWN) {
      fprintf(stderr, "Type de retour inconnu pour : %s\n",
          algos[i].name);
      exit(EXIT_FAILURE);
    }
  }
}

void set_algo_has_return(const char *name) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  algos[i].has_return = 1;
}

int algo_has_return(const char *name) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  return algos[i].has_return;
}

void unify_algo_param_type(const char *name, int index, Type type) {
  int i = find_algo_index(name);
  Type merged;
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  if (index < 0 || index >= algos[i].param_count) {
    fprintf(stderr, "Indice de parametre invalide pour %s\n", name);
    exit(EXIT_FAILURE);
  }
  merged = merge_types(algos[i].param_types[index], type);
  if (merged == T_ERROR) {
    fprintf(stderr,
        "Type incompatible pour l'argument %d de %s (%s vs %s)\n",
        index + 1, name,
        type_name(algos[i].param_types[index]),
        type_name(type));
    exit(EXIT_FAILURE);
  }
  algos[i].param_types[index] = merged;
}

Type get_algo_param_type(const char *name, int index) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  if (index < 0 || index >= algos[i].param_count) {
    fprintf(stderr, "Indice de parametre invalide pour %s\n", name);
    exit(EXIT_FAILURE);
  }
  return algos[i].param_types[index];
}

int get_param_index_of_symbol(const char *name) {
  int i = find_symbol_index(name);
  if (i == -1) {
    return -1;
  }
  if (symbols[i].kind != SYM_PARAM) {
    return -1;
  }
  return symbols[i].offset - 1;
}

int get_symbol_alias_param_index(const char *name) {
  int i = find_symbol_index(name);
  if (i == -1) {
    return -1;
  }
  return symbols[i].alias_param_index;
}

void set_symbol_alias_param_index(const char *name, int index) {
  int i = find_symbol_index(name);
  if (i == -1) {
    fprintf(stderr, "Symbole inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  symbols[i].alias_param_index = index;
}

void set_algo_return_param_index(const char *name, int index) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  algos[i].return_param_index = index;
}

int get_algo_return_param_index(const char *name) {
  int i = find_algo_index(name);
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  return algos[i].return_param_index;
}

void resolve_algo_return_type_from_params(const char *name) {
  int i = find_algo_index(name);
  int p;
  if (i == -1) {
    fprintf(stderr, "Algorithme inconnu : %s\n", name);
    exit(EXIT_FAILURE);
  }
  p = algos[i].return_param_index;
  if (p >= 0 && p < algos[i].param_count) {
    Type t = algos[i].param_types[p];
    if (t != T_UNKNOWN && t != T_ERROR) {
      Type merged = merge_types(algos[i].return_type, t);
      if (merged == T_ERROR) {
        fprintf(stderr, "Type de retour incompatible pour %s\n", name);
        exit(EXIT_FAILURE);
      }
      algos[i].return_type = merged;
    }
  }
}

void reset_param_count(void) {
  current_param_count = 0;
}

void inc_param_count(void) {
  current_param_count++;
}

void push_if_label(int n) {
  push_label(if_stack, &if_top, MAX_IFS, n, "IF");
}

int pop_if_label(void) {
  return pop_label(if_stack, &if_top, "IF");
}

int peek_if_label(void) {
  return peek_label(if_stack, if_top, "IF");
}

void push_while_label(int n) {
  push_label(while_stack, &while_top, MAX_WHILES, n, "WHILE");
}

int pop_while_label(void) {
  return pop_label(while_stack, &while_top, "WHILE");
}

int peek_while_label(void) {
  return peek_label(while_stack, while_top, "WHILE");
}

void push_for_label(int n) {
  push_label(for_stack, &for_top, MAX_FORS, n, "FOR");
}

int pop_for_label(void) {
  return pop_label(for_stack, &for_top, "FOR");
}

int peek_for_label(void) {
  return peek_label(for_stack, for_top, "FOR");
}

void push_arg_count(void) {
  if (arg_count_top >= MAX_CALLS) {
    fprintf(stderr, "Pile des arguments pleine\n");
    exit(EXIT_FAILURE);
  }
  arg_count_stack[arg_count_top] = 0;
  for (int i = 0; i < MAX_PARAMS; i++) {
    arg_type_stack[arg_count_top][i] = T_UNKNOWN;
  }
  arg_count_top++;
}

void pop_arg_count(void) {
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  arg_count_top--;
}

void reset_top_arg_count(void) {
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  arg_count_stack[arg_count_top - 1] = 0;
  for (int i = 0; i < MAX_PARAMS; i++) {
    arg_type_stack[arg_count_top - 1][i] = T_UNKNOWN;
  }
}

void inc_top_arg_count(void) {
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  if (arg_count_stack[arg_count_top - 1] >= MAX_PARAMS) {
    fprintf(stderr, "Trop d'arguments\n");
    exit(EXIT_FAILURE);
  }
  arg_count_stack[arg_count_top - 1]++;
}

int get_top_arg_count(void) {
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  return arg_count_stack[arg_count_top - 1];
}

void record_top_arg_type(Type t) {
  int idx;
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  idx = arg_count_stack[arg_count_top - 1];
  if (idx < 0 || idx >= MAX_PARAMS) {
    fprintf(stderr, "Trop d'arguments\n");
    exit(EXIT_FAILURE);
  }
  arg_type_stack[arg_count_top - 1][idx] = t;
}

Type get_top_arg_type(int index) {
  if (arg_count_top <= 0) {
    fprintf(stderr, "Pile des arguments vide\n");
    exit(EXIT_FAILURE);
  }
  if (index < 0 || index >= MAX_PARAMS) {
    fprintf(stderr, "Indice d'argument invalide\n");
    exit(EXIT_FAILURE);
  }
  return arg_type_stack[arg_count_top - 1][index];
}
