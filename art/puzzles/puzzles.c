/* Puzzle maker for the daily chess puzzle. A small engine plays games against itself with
 * some chance in its choices; every position where the side to move has a forced mate in
 * two or three, with exactly one first move that does it and no quicker mate, is written out
 * with what makes it hard or easy.
 *
 *   puzzles perft "<fen>" <depth>       count positions, to check the move generator
 *   puzzles games <count> <seed>        play games, one candidate puzzle per line:
 *                                       n|fen|line|seconds|tag|checks|material|ply|key|replies
 *                                       line: the key, Kibitz's hardest answer and so on to the
 *                                       mate; seconds: every second move that still mates in
 *                                       time (mate in three; "-" otherwise); key: quiet, sac,
 *                                       check or capture; replies: answers to the key
 *   puzzles check "<fen>"               the shortest forced mate and its first moves
 *   puzzles detail < lines              for each puzzle line, the pieces of its final mate
 *                                       ("Q:BN": the queen mates, a bishop and knight help),
 *                                       where the king is (corner, edge or middle) and the
 *                                       first move's kind
 *
 * The board is a 10x12 mailbox like the addon's rules: a1 = 21 .. h8 = 98. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define EMPTY '.'
#define OFF 'x'
#define MAXMOVES 256

typedef struct { int from, to; char promo, flag; } Move;
typedef struct {
    char b[120];
    int side, castle, ep, half, full, king[2];
} Pos;

static const int KNIGHT[8] = { 21, 19, 12, 8, -8, -12, -19, -21 };
static const int BISHOP[4] = { 11, 9, -9, -11 };
static const int ROOK[4] = { 10, -10, 1, -1 };
static const int ROYAL[8] = { 11, 9, -9, -11, 10, -10, 1, -1 };

static int white(char p) { return p >= 'A' && p <= 'Z'; }
static int owner(char p) { return (p == EMPTY || p == OFF) ? -1 : (white(p) ? 0 : 1); }
static int sq(int file, int rank) { return 21 + file + rank * 10; }
static int fileof(int s) { return (s - 21) % 10; }
static int rankof(int s) { return (s - 21) / 10; }

static unsigned long long rng_state = 88172645463325252ULL;
static unsigned long long rnd(void) {
    rng_state ^= rng_state << 13; rng_state ^= rng_state >> 7; rng_state ^= rng_state << 17;
    return rng_state;
}
static int rndint(int n) { return (int)(rnd() % (unsigned long long)n); }

static int attacked(const Pos *p, int s, int by) {
    const char *b = p->b;
    int i;
    if (by == 0) {
        if (b[s - 9] == 'P' || b[s - 11] == 'P') return 1;
    } else {
        if (b[s + 9] == 'p' || b[s + 11] == 'p') return 1;
    }
    char n = by == 0 ? 'N' : 'n', k = by == 0 ? 'K' : 'k';
    char bq = by == 0 ? 'B' : 'b', rq = by == 0 ? 'R' : 'r', q = by == 0 ? 'Q' : 'q';
    for (i = 0; i < 8; i++) {
        if (b[s + KNIGHT[i]] == n) return 1;
        if (b[s + ROYAL[i]] == k) return 1;
    }
    for (i = 0; i < 4; i++) {
        int t = s + BISHOP[i];
        while (b[t] == EMPTY) t += BISHOP[i];
        if (b[t] == bq || b[t] == q) return 1;
        t = s + ROOK[i];
        while (b[t] == EMPTY) t += ROOK[i];
        if (b[t] == rq || b[t] == q) return 1;
    }
    return 0;
}

static int in_check(const Pos *p, int side) { return attacked(p, p->king[side], 1 - side); }

static void add(Move *list, int *n, int from, int to, char flag, char promo) {
    list[*n].from = from; list[*n].to = to; list[*n].flag = flag; list[*n].promo = promo; (*n)++;
}

static int pseudo(const Pos *p, Move *list) {
    int n = 0, s, i, side = p->side;
    const char *b = p->b;
    for (s = 21; s <= 98; s++) {
        char pc = b[s];
        if (owner(pc) != side) continue;
        char kind = (char)tolower(pc);
        if (kind == 'p') {
            int dir = side == 0 ? 10 : -10, start = side == 0 ? 1 : 6, last = side == 0 ? 7 : 0;
            int t = s + dir;
            if (b[t] == EMPTY) {
                if (rankof(t) == last) {
                    add(list, &n, s, t, 0, 'q'); add(list, &n, s, t, 0, 'r');
                    add(list, &n, s, t, 0, 'b'); add(list, &n, s, t, 0, 'n');
                } else {
                    add(list, &n, s, t, 0, 0);
                    if (rankof(s) == start && b[t + dir] == EMPTY) add(list, &n, s, t + dir, 'd', 0);
                }
            }
            int caps[2] = { dir + 1, dir - 1 };
            for (i = 0; i < 2; i++) {
                t = s + caps[i];
                if (owner(b[t]) == 1 - side) {
                    if (rankof(t) == last) {
                        add(list, &n, s, t, 0, 'q'); add(list, &n, s, t, 0, 'r');
                        add(list, &n, s, t, 0, 'b'); add(list, &n, s, t, 0, 'n');
                    } else add(list, &n, s, t, 0, 0);
                } else if (t == p->ep && p->ep) add(list, &n, s, t, 'e', 0);
            }
        } else if (kind == 'n' || kind == 'k') {
            const int *d = kind == 'n' ? KNIGHT : ROYAL;
            for (i = 0; i < 8; i++) {
                int t = s + d[i];
                if (b[t] == EMPTY || owner(b[t]) == 1 - side) add(list, &n, s, t, 0, 0);
            }
            if (kind == 'k') {
                int home = side == 0 ? 25 : 95;
                int kbit = side == 0 ? 1 : 4, qbit = side == 0 ? 2 : 8;
                if (s == home && !attacked(p, s, 1 - side)) {
                    if ((p->castle & kbit) && b[s + 1] == EMPTY && b[s + 2] == EMPTY && tolower(b[s + 3]) == 'r'
                        && owner(b[s + 3]) == side && !attacked(p, s + 1, 1 - side) && !attacked(p, s + 2, 1 - side))
                        add(list, &n, s, s + 2, 'c', 0);
                    if ((p->castle & qbit) && b[s - 1] == EMPTY && b[s - 2] == EMPTY && b[s - 3] == EMPTY
                        && tolower(b[s - 4]) == 'r' && owner(b[s - 4]) == side
                        && !attacked(p, s - 1, 1 - side) && !attacked(p, s - 2, 1 - side))
                        add(list, &n, s, s - 2, 'c', 0);
                }
            }
        } else {
            const int *d = kind == 'b' ? BISHOP : (kind == 'r' ? ROOK : ROYAL);
            int count = kind == 'q' ? 8 : 4;
            for (i = 0; i < count; i++) {
                int t = s + d[i];
                while (b[t] == EMPTY) { add(list, &n, s, t, 0, 0); t += d[i]; }
                if (owner(b[t]) == 1 - side) add(list, &n, s, t, 0, 0);
            }
        }
    }
    return n;
}

static void make(Pos *p, Move m) {
    char *b = p->b;
    char pc = b[m.from];
    int side = p->side;
    p->half = (tolower(pc) == 'p' || b[m.to] != EMPTY) ? 0 : p->half + 1;
    b[m.to] = m.promo ? (side == 0 ? (char)toupper(m.promo) : m.promo) : pc;
    b[m.from] = EMPTY;
    if (m.flag == 'e') b[m.to + (side == 0 ? -10 : 10)] = EMPTY;
    if (m.flag == 'c') {
        if (m.to > m.from) { b[m.to - 1] = b[m.to + 1]; b[m.to + 1] = EMPTY; }
        else { b[m.to + 1] = b[m.to - 2]; b[m.to - 2] = EMPTY; }
    }
    if (tolower(pc) == 'k') {
        p->king[side] = m.to;
        p->castle &= side == 0 ? ~3 : ~12;
    }
    if (m.from == 21 || m.to == 21) p->castle &= ~2;
    if (m.from == 28 || m.to == 28) p->castle &= ~1;
    if (m.from == 91 || m.to == 91) p->castle &= ~8;
    if (m.from == 98 || m.to == 98) p->castle &= ~4;
    p->ep = m.flag == 'd' ? (m.from + m.to) / 2 : 0;
    if (side == 1) p->full++;
    p->side = 1 - side;
}

static int legal(const Pos *p, Move *out) {
    Move list[MAXMOVES];
    int n = pseudo(p, list), k = 0, i;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (!in_check(&q, p->side)) out[k++] = list[i];
    }
    return k;
}

static long long perft(const Pos *p, int depth) {
    Move list[MAXMOVES];
    int n = legal(p, list), i;
    if (depth == 1) return n;
    long long total = 0;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        total += perft(&q, depth - 1);
    }
    return total;
}

static int from_fen(Pos *p, const char *fen) {
    char place[100], side[4], castle[8], ep[4];
    int half = 0, full = 1, i;
    if (sscanf(fen, "%99s %3s %7s %3s %d %d", place, side, castle, ep, &half, &full) < 4) return 0;
    memset(p->b, OFF, 120);
    int rank = 7, file = 0;
    for (i = 0; place[i]; i++) {
        char c = place[i];
        if (c == '/') { rank--; file = 0; }
        else if (isdigit((unsigned char)c)) { int k; for (k = 0; k < c - '0'; k++) p->b[sq(file++, rank)] = EMPTY; }
        else p->b[sq(file++, rank)] = c;
    }
    p->side = side[0] == 'w' ? 0 : 1;
    p->castle = 0;
    if (strchr(castle, 'K')) p->castle |= 1;
    if (strchr(castle, 'Q')) p->castle |= 2;
    if (strchr(castle, 'k')) p->castle |= 4;
    if (strchr(castle, 'q')) p->castle |= 8;
    p->ep = ep[0] == '-' ? 0 : sq(ep[0] - 'a', ep[1] - '1');
    p->half = half; p->full = full;
    for (i = 21; i <= 98; i++) {
        if (p->b[i] == 'K') p->king[0] = i;
        if (p->b[i] == 'k') p->king[1] = i;
    }
    return 1;
}

static void to_fen(const Pos *p, char *out) {
    int rank, file, k = 0;
    for (rank = 7; rank >= 0; rank--) {
        int gap = 0;
        for (file = 0; file < 8; file++) {
            char c = p->b[sq(file, rank)];
            if (c == EMPTY) gap++;
            else { if (gap) out[k++] = (char)('0' + gap); gap = 0; out[k++] = c; }
        }
        if (gap) out[k++] = (char)('0' + gap);
        if (rank) out[k++] = '/';
    }
    out[k++] = ' '; out[k++] = p->side == 0 ? 'w' : 'b'; out[k++] = ' ';
    if (!p->castle) out[k++] = '-';
    if (p->castle & 1) out[k++] = 'K';
    if (p->castle & 2) out[k++] = 'Q';
    if (p->castle & 4) out[k++] = 'k';
    if (p->castle & 8) out[k++] = 'q';
    out[k++] = ' ';
    if (p->ep) { out[k++] = (char)('a' + fileof(p->ep)); out[k++] = (char)('1' + rankof(p->ep)); }
    else out[k++] = '-';
    k += sprintf(out + k, " %d %d", p->half, p->full);
    out[k] = 0;
}

static void uci(Move m, char *out) {
    sprintf(out, "%c%c%c%c", 'a' + fileof(m.from), '1' + rankof(m.from), 'a' + fileof(m.to), '1' + rankof(m.to));
    if (m.promo) { out[4] = m.promo; out[5] = 0; }
}

/* Search ------------------------------------------------------------------------------ */

static const int VALUE[128] = { ['p'] = 100, ['n'] = 320, ['b'] = 330, ['r'] = 500, ['q'] = 900, ['k'] = 0 };
#define MATE 100000

static int centrality(int s) {
    int f = fileof(s), r = rankof(s);
    int df = f < 4 ? 3 - f : f - 4, dr = r < 4 ? 3 - r : r - 4;
    return 3 - (df > dr ? df : dr);
}

static int material(const Pos *p, int side) {
    int s, total = 0;
    for (s = 21; s <= 98; s++) if (owner(p->b[s]) == side) total += VALUE[tolower(p->b[s])];
    return total;
}

static int evaluate(const Pos *p) {
    int s, score = 0;
    for (s = 21; s <= 98; s++) {
        char c = p->b[s];
        int o = owner(c);
        if (o < 0) continue;
        char k = (char)tolower(c);
        int v = VALUE[(int)k];
        if (k == 'n') v += centrality(s) * 10;
        else if (k == 'b') v += centrality(s) * 5;
        else if (k == 'p') v += (o == 0 ? rankof(s) : 7 - rankof(s)) * 6;
        else if (k == 'q') v += centrality(s) * 2;
        score += o == p->side ? v : -v;
    }
    return score;
}

static int quiesce(const Pos *p, int alpha, int beta, int depth) {
    int stand = evaluate(p);
    if (stand >= beta) return beta;
    if (stand > alpha) alpha = stand;
    if (depth == 0) return alpha;
    Move list[MAXMOVES];
    int n = pseudo(p, list), i;
    for (i = 0; i < n; i++) {
        if (p->b[list[i].to] == EMPTY && !list[i].promo) continue;
        Pos q = *p;
        make(&q, list[i]);
        if (in_check(&q, p->side)) continue;
        int score = -quiesce(&q, -beta, -alpha, depth - 1);
        if (score >= beta) return beta;
        if (score > alpha) alpha = score;
    }
    return alpha;
}

static int search(const Pos *p, int depth, int alpha, int beta, int ply) {
    Move list[MAXMOVES];
    int n = legal(p, list), i;
    if (n == 0) return in_check(p, p->side) ? -MATE + ply : 0;
    if (depth == 0) return quiesce(p, alpha, beta, 4);
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        int score = -search(&q, depth - 1, -beta, -alpha, ply + 1);
        if (score >= beta) return beta;
        if (score > alpha) alpha = score;
    }
    return alpha;
}

/* Picks a move a bit like a club player: scores every move, then takes one near the best. */
static Move choose(const Pos *p, int depth, int noise, int margin) {
    Move list[MAXMOVES];
    int scores[MAXMOVES], n = legal(p, list), i, best = -MATE * 2;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        scores[i] = -search(&q, depth - 1, -MATE * 2, MATE * 2, 1) + (noise ? rndint(2 * noise + 1) - noise : 0);
        if (scores[i] > best) best = scores[i];
    }
    int close[MAXMOVES], k = 0;
    for (i = 0; i < n; i++) if (scores[i] >= best - margin) close[k++] = i;
    return list[close[rndint(k)]];
}

/* Puzzles ----------------------------------------------------------------------------- */

/* Whether the side to move has any legal move, stopping at the first. */
static int has_legal(const Pos *p) {
    Move list[MAXMOVES];
    int n = pseudo(p, list), i;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (!in_check(&q, p->side)) return 1;
    }
    return 0;
}

static int is_mate(const Pos *p) { return in_check(p, p->side) && !has_legal(p); }

/* The mating moves, looking only at checks. */
static int mates_in_one(const Pos *p, Move *out) {
    Move list[MAXMOVES];
    int n = legal(p, list), k = 0, i;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (in_check(&q, q.side) && !has_legal(&q)) { if (out) out[k] = list[i]; k++; }
    }
    return k;
}

static int checks(const Pos *p) {
    Move list[MAXMOVES];
    int n = legal(p, list), k = 0, i;
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (in_check(&q, q.side)) k++;
    }
    return k;
}

/* The attacker's moves, checks first, then captures, then the rest: mates are found sooner. */
static int ordered(const Pos *p, Move *out) {
    Move list[MAXMOVES];
    int n = legal(p, list), k = 0, i, pass;
    int gives[MAXMOVES];
    for (i = 0; i < n; i++) {
        Pos q = *p;
        make(&q, list[i]);
        gives[i] = in_check(&q, q.side) ? 0 : (p->b[list[i].to] != EMPTY || list[i].promo ? 1 : 2);
    }
    for (pass = 0; pass < 3; pass++)
        for (i = 0; i < n; i++) if (gives[i] == pass) out[k++] = list[i];
    return k;
}

static int forced(const Pos *p, int n);

/* After the attacker's move: mate already, or every answer still leaves a mate within n. */
static int answers_lose(const Pos *q, int n) {
    Move replies[MAXMOVES];
    int r = legal(q, replies), j;
    if (r == 0) return in_check(q, q->side);
    if (n == 0) return 0;
    for (j = 0; j < r; j++) {
        Pos t = *q;
        make(&t, replies[j]);
        if (!forced(&t, n)) return 0;
    }
    return 1;
}

/* Whether the side to move mates within n moves whatever the answers. */
static int forced(const Pos *p, int n) {
    if (n == 1) return mates_in_one(p, NULL) > 0;
    Move list[MAXMOVES];
    int k = ordered(p, list), i;
    for (i = 0; i < k; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (answers_lose(&q, n - 1)) return 1;
    }
    return 0;
}

/* The first moves that mate within n, stopping past most. */
static int keys(const Pos *p, int n, Move *out, int most) {
    Move list[MAXMOVES];
    int k = ordered(p, list), found = 0, i;
    for (i = 0; i < k && found < most; i++) {
        Pos q = *p;
        make(&q, list[i]);
        if (answers_lose(&q, n - 1)) out[found++] = list[i];
    }
    return found;
}

/* How many first moves would mate within n from here: fewer is harder to find. */
static int count_keys(const Pos *p, int n) {
    Move out[MAXMOVES];
    return keys(p, n, out, MAXMOVES);
}

/* What the final mate looks like, for the hint. */
static const char *tag(const Pos *before, Move m) {
    Pos q = *before;
    make(&q, m);
    char kind = (char)tolower(before->b[m.from]);
    if (m.promo) kind = m.promo;
    int king = q.king[q.side], side = q.side, i, smothered = 1;
    for (i = 0; i < 8; i++) {
        char c = q.b[king + ROYAL[i]];
        if (c != OFF && owner(c) != side) smothered = 0;
    }
    if (kind == 'n' && smothered) return "smothered";
    int back = side == 0 ? 0 : 7;
    if ((kind == 'r' || kind == 'q') && rankof(king) == back && rankof(m.to) == back) {
        int up = side == 0 ? 10 : -10, blocked = 1;
        for (i = -1; i <= 1; i++) {
            char c = q.b[king + up + i];
            if (c != OFF && owner(c) != side) blocked = 0;
        }
        if (blocked) return "backrank";
    }
    switch (kind) {
        case 'q': return "queen";
        case 'r': return "rook";
        case 'b': return "bishop";
        case 'n': return "knight";
        case 'p': return "pawn";
        default: return "king";
    }
}

static int balance(const Pos *p) { return (material(p, p->side) - material(p, 1 - p->side)) / 100; }

/* What kind of first move the key is: a sacrifice (a piece worth more than what it takes,
 * left where it can be taken), a check, a capture, or quiet. */
static int takeable(const Pos *q, int s) {
    Move list[MAXMOVES];
    int n = legal(q, list), i;
    for (i = 0; i < n; i++) if (list[i].to == s) return 1;
    return 0;
}

static const char *key_kind(const Pos *p, Move m) {
    char moved = (char)tolower(p->b[m.from]), taken = p->b[m.to];
    int worth = VALUE[(int)moved], gain = taken == EMPTY ? 0 : VALUE[tolower(taken)];
    Pos q = *p;
    make(&q, m);
    if (worth >= 300 && worth > gain + 100 && takeable(&q, m.to)) return "sac";
    if (in_check(&q, q.side)) return "check";
    if (taken != EMPTY || m.flag == 'e') return "capture";
    return "quiet";
}

/* Kibitz's hardest answer: one that leaves no quicker mate if there is one, then the one that
 * leaves the fewest ways to finish. */
static Move hardest(const Pos *q, int left) {
    Move replies[MAXMOVES];
    int r = legal(q, replies), i, best = 0, bestScore = -1;
    for (i = 0; i < r; i++) {
        Pos t = *q;
        make(&t, replies[i]);
        int quicker = left > 1 && forced(&t, left - 1);
        int ways = count_keys(&t, left);
        int score = (quicker ? 0 : 1000) - ways;
        if (score > bestScore) { bestScore = score; best = i; }
    }
    return replies[best];
}

static void emit(const Pos *p, int n, Move key, int ply) {
    char fen[100], u[8], line[80] = "", seconds[400] = "-";
    to_fen(p, fen);
    Pos at = *p;
    Move m = key, last = key;
    int left = n, moves = 0, replies;
    {
        Move list[MAXMOVES];
        Pos q = *p;
        make(&q, key);
        replies = legal(&q, list);
    }
    Pos before = *p;
    while (1) {
        uci(m, u);
        if (moves) strcat(line, " ");
        strcat(line, u);
        moves++;
        before = at;
        make(&at, m);
        last = m;
        left--;
        if (is_mate(&at) || left < 0) break;
        Move answer = hardest(&at, left);
        uci(answer, u);
        strcat(line, " ");
        strcat(line, u);
        make(&at, answer);
        Move next[MAXMOVES];
        int k = keys(&at, left, next, MAXMOVES);
        if (k == 0) break;
        if (n == 3 && left == 2) {
            int j;
            seconds[0] = 0;
            for (j = 0; j < k; j++) {
                uci(next[j], u);
                if (j) strcat(seconds, ",");
                strcat(seconds, u);
            }
        }
        m = next[0];
    }
    printf("%d|%s|%s|%s|%s|%d|%d|%d|%s|%d\n", n, fen, line, seconds, tag(&before, last), checks(p), balance(p), ply,
           key_kind(p, key), replies);
}

/* A cheap first look: mates need a king with little room, or a check to start from. */
static int promising(const Pos *p) {
    int enemy = 1 - p->side, king = p->king[enemy], room = 0, i;
    for (i = 0; i < 8; i++) {
        int t = king + ROYAL[i];
        if (p->b[t] == OFF || owner(p->b[t]) == enemy) continue;
        if (!attacked(p, t, p->side)) room++;
    }
    return room <= 3 || checks(p) > 0;
}

/* Whether the piece on s attacks t (the way it captures, through empty squares). */
static int hits(const Pos *p, int s, int t) {
    char c = p->b[s], k = (char)tolower(c);
    int i, d = t - s;
    if (k == 'p') return white(c) ? (d == 9 || d == 11) : (d == -9 || d == -11);
    if (k == 'n') { for (i = 0; i < 8; i++) if (d == KNIGHT[i]) return 1; return 0; }
    if (k == 'k') { for (i = 0; i < 8; i++) if (d == ROYAL[i]) return 1; return 0; }
    const int *dirs = k == 'b' ? BISHOP : (k == 'r' ? ROOK : ROYAL);
    int count = k == 'q' ? 8 : 4;
    for (i = 0; i < count; i++) {
        int x = s + dirs[i];
        while (p->b[x] != OFF) {
            if (x == t) return 1;
            if (p->b[x] != EMPTY) break;
            x += dirs[i];
        }
    }
    return 0;
}

/* The pieces in a finished mate: the one that mates, then every other attacker that guards a
 * square next to the king or the mating piece, written like "Q:BN". */
static void mate_pieces(const Pos *mated, int square, char *out) {
    int side = mated->side, king = mated->king[side], s, i, n = 0;
    char seen[8] = { 0 };
    out[n++] = (char)toupper(mated->b[square]);
    out[n++] = ':';
    const char *order = "QRBNPK";
    for (s = 21; s <= 98; s++) {
        if (s == square || owner(mated->b[s]) != 1 - side) continue;
        int helps = hits(mated, s, square);
        for (i = 0; i < 8 && !helps; i++) {
            int t = king + ROYAL[i];
            if (mated->b[t] == OFF || owner(mated->b[t]) == side) continue;
            if (hits(mated, s, t)) helps = 1;
        }
        if (helps) {
            const char *at = strchr(order, toupper(mated->b[s]));
            if (at) seen[at - order]++;
        }
    }
    for (i = 0; i < 6; i++) while (seen[i]-- > 0) out[n++] = order[i];
    out[n] = 0;
}

/* For each puzzle line read in, the pieces of its final mate and where the king stands. */
static void detail(void) {
    char line[1024];
    while (fgets(line, sizeof line, stdin)) {
        char *f[4];
        int n = 0;
        char *tok = strtok(line, "|");
        while (tok && n < 4) { f[n++] = tok; tok = strtok(NULL, "|"); }
        if (n < 3) continue;
        Pos p;
        if (!from_fen(&p, f[1])) continue;
        char moves[256];
        strncpy(moves, f[2], 255);
        moves[255] = 0;
        int last = 0;
        const char *kind = "-";
        Pos start = p;
        for (char *u = strtok(moves, " "); u; u = strtok(NULL, " ")) {
            Move list[MAXMOVES];
            int c = legal(&p, list), k, found = 0;
            for (k = 0; k < c; k++) {
                char v[8];
                uci(list[k], v);
                if (!strcmp(v, u)) {
                    if (kind[0] == '-') kind = key_kind(&start, list[k]);
                    make(&p, list[k]);
                    last = list[k].to;
                    found = 1;
                    break;
                }
            }
            if (!found) break;
        }
        char pieces[16];
        mate_pieces(&p, last, pieces);
        int king = p.king[p.side], f0 = fileof(king), r0 = rankof(king);
        const char *where = ((f0 == 0 || f0 == 7) && (r0 == 0 || r0 == 7)) ? "corner"
            : ((f0 == 0 || f0 == 7 || r0 == 0 || r0 == 7) ? "edge" : "middle");
        printf("%s|%s|%s\n", pieces, where, kind);
    }
}

static const char *START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";

static void games(int count, int seed) {
    int g;
    rng_state ^= (unsigned long long)seed * 2654435761ULL;
    for (int warm = 0; warm < 10; warm++) rnd();
    for (g = 0; g < count; g++) {
        Pos p;
        from_fen(&p, START);
        int ply, found[4] = { 0, 0, 0, 0 };
        int depth = 2, noise = 15 + rndint(40), margin = 20 + rndint(60);
        for (ply = 0; ply < 200; ply++) {
            if (!has_legal(&p) || p.half >= 100) break;
            int ahead = balance(&p);
            if (ply >= 16 && ahead <= 3 && ahead >= -12 && promising(&p) && mates_in_one(&p, NULL) == 0) {
                Move key[2];
                if (!found[2] && keys(&p, 2, key, 2) == 1) { emit(&p, 2, key[0], ply); found[2] = 1; }
                else if (!found[3] && !forced(&p, 2) && keys(&p, 3, key, 2) == 1) { emit(&p, 3, key[0], ply); found[3] = 1; }
            }
            if (found[2] && found[3]) break;
            Move m = ply < 6 ? choose(&p, 1, 40, 80) : choose(&p, depth, noise, margin);
            make(&p, m);
        }
        fflush(stdout);
    }
}

int main(int argc, char **argv) {
    if (argc >= 4 && !strcmp(argv[1], "perft")) {
        Pos p;
        if (!from_fen(&p, argv[2])) return 1;
        int depth = atoi(argv[3]), d;
        for (d = 1; d <= depth; d++) printf("%d %lld\n", d, perft(&p, d));
        return 0;
    }
    if (argc >= 4 && !strcmp(argv[1], "games")) {
        games(atoi(argv[2]), atoi(argv[3]));
        return 0;
    }
    if (argc >= 2 && !strcmp(argv[1], "detail")) {
        detail();
        return 0;
    }
    if (argc >= 3 && !strcmp(argv[1], "check")) {
        Pos p;
        if (!from_fen(&p, argv[2])) return 1;
        int n, i;
        for (n = 1; n <= 3; n++) {
            Move out[MAXMOVES];
            int k = keys(&p, n, out, MAXMOVES);
            if (!k) continue;
            char u[8];
            printf("mate in %d: %d first moves", n, k);
            for (i = 0; i < k; i++) { uci(out[i], u); printf(" %s", u); }
            printf("\n");
            return 0;
        }
        printf("no mate in three\n");
        return 0;
    }
    fprintf(stderr, "usage: puzzles perft <fen> <depth> | games <count> <seed> | check <fen>\n");
    return 2;
}
