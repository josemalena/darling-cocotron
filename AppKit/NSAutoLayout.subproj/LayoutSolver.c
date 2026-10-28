/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// La tabla del simplex: cada fila básica dice «símbolo = constante + Σ coef·s»
// sobre los símbolos no básicos. Los símbolos son de cuatro clases:
// externos (las variables del usuario, sin signo), de holgura (≥ 0, para las
// desigualdades), de error (≥ 0, miden cuánto se viola una preferencia; van
// en el objetivo con su peso) y dummy (marcan una igualdad obligatoria).
// Las filas guardan sus celdas en arreglos chicos sin ordenar: el sistema de
// una ventana tiene cientos de símbolos, no miles.

#include "LayoutSolver.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

enum { SymbolInvalid, SymbolExternal, SymbolSlack, SymbolError, SymbolDummy };

typedef struct {
    double constant;
    int count, capacity;
    int *symbols;
    double *coefficients;
} Row;

struct LayoutSolver {
    // Por símbolo: su clase y, si es básico, la fila que lo define.
    unsigned char *types;
    Row **basic;
    int symbolCount, symbolCapacity;
    // Variable del usuario → símbolo externo.
    int *variables;
    int variableCount, variableCapacity;
    Row objective;
    Row *artificial;
};

static int nearZero(double v) {
    return fabs(v) < 1.0e-8;
}

// --- Filas ------------------------------------------------------------------

static Row *rowNew(double constant) {
    Row *row = calloc(1, sizeof(Row));
    if (row != NULL)
        row->constant = constant;
    return row;
}

static void rowFreeCells(Row *row) {
    free(row->symbols);
    free(row->coefficients);
    row->symbols = NULL;
    row->coefficients = NULL;
    row->count = row->capacity = 0;
}

static void rowFree(Row *row) {
    if (row != NULL) {
        rowFreeCells(row);
        free(row);
    }
}

static Row *rowCopy(const Row *src) {
    Row *row = rowNew(src->constant);
    if (row == NULL)
        return NULL;
    if (src->count > 0) {
        row->symbols = malloc(sizeof(int) * src->count);
        row->coefficients = malloc(sizeof(double) * src->count);
        if (row->symbols == NULL || row->coefficients == NULL) {
            rowFree(row);
            return NULL;
        }
        memcpy(row->symbols, src->symbols, sizeof(int) * src->count);
        memcpy(row->coefficients, src->coefficients, sizeof(double) * src->count);
        row->count = row->capacity = src->count;
    }
    return row;
}

static int rowFind(const Row *row, int symbol) {
    for (int i = 0; i < row->count; i++)
        if (row->symbols[i] == symbol)
            return i;
    return -1;
}

static double rowCoefficient(const Row *row, int symbol) {
    int i = rowFind(row, symbol);
    return i < 0 ? 0.0 : row->coefficients[i];
}

static void rowRemoveAt(Row *row, int i) {
    row->count--;
    row->symbols[i] = row->symbols[row->count];
    row->coefficients[i] = row->coefficients[row->count];
}

static void rowRemove(Row *row, int symbol) {
    int i = rowFind(row, symbol);
    if (i >= 0)
        rowRemoveAt(row, i);
}

static int rowInsertSymbol(Row *row, int symbol, double coefficient) {
    int i = rowFind(row, symbol);
    if (i >= 0) {
        row->coefficients[i] += coefficient;
        if (nearZero(row->coefficients[i]))
            rowRemoveAt(row, i);
        return 1;
    }
    if (nearZero(coefficient))
        return 1;
    if (row->count == row->capacity) {
        int capacity = row->capacity ? row->capacity * 2 : 8;
        int *symbols = realloc(row->symbols, sizeof(int) * capacity);
        if (symbols == NULL)
            return 0;
        row->symbols = symbols;
        double *coefficients = realloc(row->coefficients, sizeof(double) * capacity);
        if (coefficients == NULL)
            return 0;
        row->coefficients = coefficients;
        row->capacity = capacity;
    }
    row->symbols[row->count] = symbol;
    row->coefficients[row->count] = coefficient;
    row->count++;
    return 1;
}

static int rowInsertRow(Row *row, const Row *other, double coefficient) {
    row->constant += other->constant * coefficient;
    for (int i = 0; i < other->count; i++)
        if (!rowInsertSymbol(row, other->symbols[i], other->coefficients[i] * coefficient))
            return 0;
    return 1;
}

static void rowReverseSign(Row *row) {
    row->constant = -row->constant;
    for (int i = 0; i < row->count; i++)
        row->coefficients[i] = -row->coefficients[i];
}

// La fila dice 0 = constante + … + a·símbolo + …; se despeja el símbolo.
static void rowSolveFor(Row *row, int symbol) {
    int i = rowFind(row, symbol);
    double coefficient = -1.0 / row->coefficients[i];
    rowRemoveAt(row, i);
    row->constant *= coefficient;
    for (int k = 0; k < row->count; k++)
        row->coefficients[k] *= coefficient;
}

// La fila dice lhs = …; se despeja rhs, que pasa a ser el básico.
static void rowSolveForPair(Row *row, int lhs, int rhs) {
    rowInsertSymbol(row, lhs, -1.0);
    rowSolveFor(row, rhs);
}

static int rowSubstitute(Row *row, int symbol, const Row *definition) {
    int i = rowFind(row, symbol);
    if (i < 0)
        return 1;
    double coefficient = row->coefficients[i];
    rowRemoveAt(row, i);
    return rowInsertRow(row, definition, coefficient);
}

// --- Símbolos ---------------------------------------------------------------

static int newSymbol(LayoutSolver *s, int type) {
    if (s->symbolCount == s->symbolCapacity) {
        int capacity = s->symbolCapacity ? s->symbolCapacity * 2 : 64;
        unsigned char *types = realloc(s->types, capacity);
        if (types == NULL)
            return -1;
        s->types = types;
        Row **basic = realloc(s->basic, sizeof(Row *) * capacity);
        if (basic == NULL)
            return -1;
        s->basic = basic;
        s->symbolCapacity = capacity;
    }
    // El símbolo 0 queda como «inválido».
    if (s->symbolCount == 0) {
        s->types[0] = SymbolInvalid;
        s->basic[0] = NULL;
        s->symbolCount = 1;
    }
    int symbol = s->symbolCount++;
    s->types[symbol] = (unsigned char) type;
    s->basic[symbol] = NULL;
    return symbol;
}

LayoutSolver *LayoutSolverCreate(void) {
    return calloc(1, sizeof(LayoutSolver));
}

void LayoutSolverDestroy(LayoutSolver *s) {
    if (s == NULL)
        return;
    for (int i = 0; i < s->symbolCount; i++)
        rowFree(s->basic[i]);
    free(s->basic);
    free(s->types);
    free(s->variables);
    rowFreeCells(&s->objective);
    free(s);
}

int LayoutSolverNewVariable(LayoutSolver *s) {
    if (s->variableCount == s->variableCapacity) {
        int capacity = s->variableCapacity ? s->variableCapacity * 2 : 64;
        int *variables = realloc(s->variables, sizeof(int) * capacity);
        if (variables == NULL)
            return -1;
        s->variables = variables;
        s->variableCapacity = capacity;
    }
    int symbol = newSymbol(s, SymbolExternal);
    if (symbol < 0)
        return -1;
    s->variables[s->variableCount] = symbol;
    return s->variableCount++;
}

double LayoutSolverValue(LayoutSolver *s, int variable) {
    if (variable < 0 || variable >= s->variableCount)
        return 0.0;
    Row *row = s->basic[s->variables[variable]];
    return row != NULL ? row->constant : 0.0;
}

// --- Simplex ----------------------------------------------------------------

// Reemplaza el símbolo por su definición en todas las filas y en el objetivo.
static void substitute(LayoutSolver *s, int symbol, const Row *definition) {
    for (int i = 1; i < s->symbolCount; i++)
        if (s->basic[i] != NULL)
            rowSubstitute(s->basic[i], symbol, definition);
    rowSubstitute(&s->objective, symbol, definition);
    if (s->artificial != NULL)
        rowSubstitute(s->artificial, symbol, definition);
}

static int pivot(LayoutSolver *s, int leaving, int entering) {
    Row *row = s->basic[leaving];
    s->basic[leaving] = NULL;
    rowSolveForPair(row, leaving, entering);
    substitute(s, entering, row);
    s->basic[entering] = row;
    return 1;
}

// Mientras el objetivo tenga un símbolo con coeficiente negativo, bajarlo:
// entra ese símbolo y sale la fila que primero se vuelve cero (la de menor
// razón constante / −coeficiente entre las que no son externas).
static int optimize(LayoutSolver *s, Row *objective) {
    for (int guard = 0; guard < 100000; guard++) {
        int entering = 0;
        for (int i = 0; i < objective->count; i++)
            if (s->types[objective->symbols[i]] != SymbolDummy && objective->coefficients[i] < 0.0) {
                entering = objective->symbols[i];
                break;
            }
        if (entering == 0)
            return 1;
        int leaving = 0;
        double best = INFINITY;
        for (int i = 1; i < s->symbolCount; i++) {
            Row *row = s->basic[i];
            if (row == NULL || s->types[i] == SymbolExternal)
                continue;
            double coefficient = rowCoefficient(row, entering);
            if (coefficient < 0.0) {
                double ratio = -row->constant / coefficient;
                if (ratio < best) {
                    best = ratio;
                    leaving = i;
                }
            }
        }
        if (leaving == 0)
            return 0; // objetivo no acotado: no pasa con pesos positivos
        pivot(s, leaving, entering);
    }
    return 0;
}

static int anyPivotableSymbol(LayoutSolver *s, const Row *row) {
    for (int i = 0; i < row->count; i++) {
        int type = s->types[row->symbols[i]];
        if (type == SymbolSlack || type == SymbolError)
            return row->symbols[i];
    }
    return 0;
}

// Cuando la fila nueva no tiene un sujeto fácil: una variable artificial, que
// se minimiza; si llega a cero, la restricción se puede cumplir.
static int addWithArtificialVariable(LayoutSolver *s, Row *row) {
    int artificial = newSymbol(s, SymbolSlack);
    if (artificial < 0)
        return 0;
    s->basic[artificial] = rowCopy(row);
    s->artificial = rowCopy(row);
    if (s->basic[artificial] == NULL || s->artificial == NULL) {
        rowFree(s->basic[artificial]);
        s->basic[artificial] = NULL;
        rowFree(s->artificial);
        s->artificial = NULL;
        return 0;
    }
    optimize(s, s->artificial);
    int success = nearZero(s->artificial->constant);
    rowFree(s->artificial);
    s->artificial = NULL;

    Row *artificialRow = s->basic[artificial];
    if (artificialRow != NULL) {
        s->basic[artificial] = NULL;
        if (artificialRow->count == 0) {
            rowFree(artificialRow);
        } else {
            int entering = anyPivotableSymbol(s, artificialRow);
            if (entering == 0) {
                rowFree(artificialRow);
                success = 0;
            } else {
                rowSolveForPair(artificialRow, artificial, entering);
                substitute(s, entering, artificialRow);
                s->basic[entering] = artificialRow;
            }
        }
    }
    for (int i = 1; i < s->symbolCount; i++)
        if (s->basic[i] != NULL)
            rowRemove(s->basic[i], artificial);
    rowRemove(&s->objective, artificial);
    rowFree(row);
    return success;
}

// El peso en el objetivo de una prioridad no obligatoria. Auto Layout trata
// las prioridades casi como niveles: una de 750 le gana a muchas de 250. Con
// un factor 100 cada 250 puntos, y los «stays» del motor (prioridad < 1) muy
// por debajo de todo.
static double priorityWeight(double priority) {
    return pow(10.0, priority / 125.0);
}

int LayoutSolverAddConstraint(LayoutSolver *s, const int *vars, const double *coefs,
                              int count, double constant, int relation, double priority) {
    Row *row = rowNew(constant);
    if (row == NULL)
        return 0;
    int required = priority >= LayoutPriorityRequired;
    for (int i = 0; i < count; i++) {
        if (vars[i] < 0 || vars[i] >= s->variableCount || nearZero(coefs[i]))
            continue;
        int symbol = s->variables[vars[i]];
        if (s->basic[symbol] != NULL)
            rowInsertRow(row, s->basic[symbol], coefs[i]);
        else
            rowInsertSymbol(row, symbol, coefs[i]);
    }

    // Los marcadores identifican la restricción en la tabla.
    int marker = 0, other = 0;
    double weight = required ? 0.0 : priorityWeight(priority);
    if (relation != LayoutRelationEqual) {
        double sign = relation == LayoutRelationLessOrEqual ? 1.0 : -1.0;
        marker = newSymbol(s, SymbolSlack);
        rowInsertSymbol(row, marker, sign);
        if (!required) {
            other = newSymbol(s, SymbolError);
            rowInsertSymbol(row, other, -sign);
            rowInsertSymbol(&s->objective, other, weight);
        }
    } else if (!required) {
        marker = newSymbol(s, SymbolError);
        other = newSymbol(s, SymbolError);
        rowInsertSymbol(row, marker, -1.0);
        rowInsertSymbol(row, other, 1.0);
        rowInsertSymbol(&s->objective, marker, weight);
        rowInsertSymbol(&s->objective, other, weight);
    } else {
        marker = newSymbol(s, SymbolDummy);
        rowInsertSymbol(row, marker, 1.0);
    }
    if (row->constant < 0.0)
        rowReverseSign(row);

    // El sujeto: una variable externa, o un marcador de holgura o error que
    // entre con coeficiente negativo (así queda ≥ 0).
    int subject = 0;
    for (int i = 0; i < row->count && subject == 0; i++)
        if (s->types[row->symbols[i]] == SymbolExternal)
            subject = row->symbols[i];
    if (subject == 0) {
        int candidates[2] = {marker, other};
        for (int k = 0; k < 2 && subject == 0; k++) {
            int type = candidates[k] ? s->types[candidates[k]] : SymbolInvalid;
            if ((type == SymbolSlack || type == SymbolError) && rowCoefficient(row, candidates[k]) < 0.0)
                subject = candidates[k];
        }
    }
    if (subject == 0) {
        int allDummies = 1;
        for (int i = 0; i < row->count; i++)
            if (s->types[row->symbols[i]] != SymbolDummy)
                allDummies = 0;
        if (allDummies) {
            if (!nearZero(row->constant)) {
                rowFree(row);
                return 0;
            }
            subject = marker;
        }
    }

    if (subject == 0) {
        if (!addWithArtificialVariable(s, row))
            return 0;
    } else {
        rowSolveFor(row, subject);
        substitute(s, subject, row);
        s->basic[subject] = row;
    }
    optimize(s, &s->objective);
    return 1;
}
