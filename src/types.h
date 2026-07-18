#ifndef TYPES_H
#define TYPES_H

typedef enum {
  T_UNKNOWN = 0,
  T_INT,
  T_BOOL,
  T_ERROR
} Type;

typedef enum {
  SYM_PARAM,
  SYM_LOCAL
} SymKind;

#define MAX_SYMBOLS 256
#define MAX_IFS 256
#define MAX_WHILES 256
#define MAX_FORS 256
#define MAX_ALGOS 128
#define MAX_CALLS 256
#define MAX_PARAMS 64

typedef struct {
  char *name;
  Type type;
  int offset;
  SymKind kind;
  int alias_param_index;
} Symbol;

typedef struct {
  char *name;
  int param_count;
  Type param_types[MAX_PARAMS];
  int local_count;
  Type return_type;
  int is_defined;
  int has_return;
  int return_param_index;
} Algo;

/* Tables globales */
extern Symbol symbols[MAX_SYMBOLS];
extern int symbol_count;

extern Algo algos[MAX_ALGOS];
extern int algo_count;

extern int current_param_count;

/* Gestion des symboles */
void reset_symbols(void);
int find_symbol(const char *name);
void declare_param(const char *name, Type type);
void declare_local(const char *name, Type type);
int current_local_count(void);

/* Gestion des algorithmes */
int declare_algo_header(const char *name, int param_count);
void update_algo_local_count(const char *name, int local_count);
int find_algo(const char *name);
int ensure_algo_exists(const char *name, int param_count);
void set_algo_return_type(const char *name, Type type);
Type get_algo_return_type(const char *name);
void validate_algos_defined(void);

/* Gestion des compteurs */
void reset_param_count(void);
void inc_param_count(void);

/* Gestion des appels */
void push_arg_count(void);
void pop_arg_count(void);
void reset_top_arg_count(void);
void inc_top_arg_count(void);
int get_top_arg_count(void);
void record_top_arg_type(Type t);
Type get_top_arg_type(int index);

/* Gestion avancée des algorithmes */
void set_algo_has_return(const char *name);
int algo_has_return(const char *name);
void unify_algo_param_type(const char *name, int index, Type type);
Type get_algo_param_type(const char *name, int index);
int get_param_index_of_symbol(const char *name);
int get_symbol_alias_param_index(const char *name);
void set_symbol_alias_param_index(const char *name, int index);

void set_algo_return_param_index(const char *name, int index);
int get_algo_return_param_index(const char *name);
void resolve_algo_return_type_from_params(const char *name);

/* Gestion des labels */
void push_if_label(int n);
int pop_if_label(void);
int peek_if_label(void);
void push_while_label(int n);
int pop_while_label(void);
int peek_while_label(void);
void push_for_label(int n);
int pop_for_label(void);
int peek_for_label(void);

/* Types */
const char *type_name(Type t);
int types_compatible(Type expected, Type actual);
Type merge_types(Type a, Type b);

#endif
