// Labour-market ABM: all C++ variants used in the paper
// "Bounds Checking, Loop Structure, and Algorithm Design in Julia and C++".
//
// Compile twice from this single file:
//   unchecked: every indexed access uses operator[]
//   checked:   -DCHECKED, every indexed access uses .at()
//
// Usage: labour_model <variant> <init_file> <steps> <reps> <warmups>
//   variant: baseline | index | range
// Prints one CSV line per measured run:
//   rep,seconds,final_unemployment,final_active_labour,final_avg_res_wage

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

#ifdef CHECKED
#define AT(v, i) (v).at(i)
#else
#define AT(v, i) (v)[i]
#endif

struct Population {
    std::vector<int32_t> wf;     // employer firm ID (0-based), -1 = unemployed
    std::vector<double> wrw;     // reservation wage
    std::vector<double> prod;    // productivity
    std::vector<double> des;     // desired labour per firm
    std::vector<double> off;     // offered wage per firm
};

static Population read_population(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw std::runtime_error("cannot open " + path);
    int64_t W = 0, F = 0;
    in.read(reinterpret_cast<char*>(&W), sizeof W);
    in.read(reinterpret_cast<char*>(&F), sizeof F);
    Population p;
    p.wf.resize(W); p.wrw.resize(W); p.prod.resize(W); p.des.resize(F); p.off.resize(F);
    in.read(reinterpret_cast<char*>(p.wf.data()), W * sizeof(int32_t));
    in.read(reinterpret_cast<char*>(p.wrw.data()), W * sizeof(double));
    in.read(reinterpret_cast<char*>(p.prod.data()), W * sizeof(double));
    in.read(reinterpret_cast<char*>(p.des.data()), F * sizeof(double));
    in.read(reinterpret_cast<char*>(p.off.data()), F * sizeof(double));
    if (!in) throw std::runtime_error("init file too short: " + path);
    return p;
}

static void validate(const Population& p, size_t W, size_t F) {
    if (p.wf.size() != W || p.wrw.size() != W || p.prod.size() != W ||
        p.des.size() != F || p.off.size() != F)
        throw std::invalid_argument("Input vectors do not match n_individuals or n_firms.");
    for (int32_t fid : p.wf)
        if (fid < -1 || fid > static_cast<int32_t>(F) - 1)
            throw std::invalid_argument("worker_firm contains an invalid firm ID.");
}

struct Metrics { std::vector<double> unemp, active, avgrw; };

static inline void compute_labour(const Population& p, std::vector<double>& lab, int W) {
    const auto& wf = p.wf; const auto& prod = p.prod;
    std::fill(lab.begin(), lab.end(), 0.0);
    for (int i = 0; i < W; ++i) {
        int fid = AT(wf, i);
        if (fid != -1) AT(lab, fid) += AT(prod, i);
    }
}

static inline void record(const Population& p, const std::vector<double>& lab, int W, int step, Metrics& m) {
    const auto& wf = p.wf; const auto& wrw = p.wrw;
    int nun = 0; double rws = 0.0;
    for (int i = 0; i < W; ++i) {
        if (AT(wf, i) == -1) { ++nun; rws += AT(wrw, i); }
    }
    double s = 0.0;
    for (double x : lab) s += x;
    m.unemp[step] = static_cast<double>(nun) / W;
    m.active[step] = s;
    m.avgrw[step] = nun > 0 ? rws / nun : 0.0;
}

static void simulate_baseline(Population& p, int steps, Metrics& m) {
    auto& wf = p.wf; auto& wrw = p.wrw; const auto& prod = p.prod;
    const auto& des = p.des; const auto& off = p.off;
    const int W = static_cast<int>(wf.size()), F = static_cast<int>(des.size());
    std::vector<double> lab(F, 0.0);
    for (int step = 0; step < steps; ++step) {
        compute_labour(p, lab, W);
        for (int fid = 0; fid < F; ++fid) {
            double excess = AT(lab, fid) - AT(des, fid);
            if (excess > 0.0) {
                for (int i = 0; i < W; ++i) {
                    if (AT(wf, i) == fid) {
                        excess -= AT(prod, i);
                        AT(wf, i) = -1;
                        AT(wrw, i) = std::max(10.0, AT(wrw, i) * 0.9);
                        if (excess <= 0.0) break;
                    }
                }
            }
        }
        compute_labour(p, lab, W);
        for (int fid = 0; fid < F; ++fid) {
            double needed = AT(des, fid) - AT(lab, fid);
            if (needed > 0.0) {
                int hired = 0;
                for (int i = 0; i < W; ++i) {
                    if (AT(wf, i) == -1) {
                        if (AT(off, fid) >= AT(wrw, i)) {
                            AT(wf, i) = fid;
                            AT(lab, fid) += AT(prod, i);
                            needed -= AT(prod, i);
                            hired += 1;
                            AT(wrw, i) = AT(off, fid) * 1.05;
                            if (needed <= 0.0 || hired >= 10) break;
                        }
                    }
                }
            }
        }
        for (int i = 0; i < W; ++i) {
            if (AT(wf, i) == -1) AT(wrw, i) = std::max(10.0, AT(wrw, i) * 0.98);
        }
        record(p, lab, W, step, m);
    }
}

template <bool RANGE>
static void simulate_opt(Population& p, int steps, Metrics& m) {
    auto& wf = p.wf; auto& wrw = p.wrw; const auto& prod = p.prod;
    const auto& des = p.des; const auto& off = p.off;
    const int W = static_cast<int>(wf.size()), F = static_cast<int>(des.size());
    validate(p, W, F);
    std::vector<double> lab(F, 0.0), excess(F, 0.0);
    std::vector<int32_t> uidx;
    uidx.reserve(W);
    for (int step = 0; step < steps; ++step) {
        compute_labour(p, lab, W);
        for (int f = 0; f < F; ++f) AT(excess, f) = AT(lab, f) - AT(des, f);
        for (int i = 0; i < W; ++i) {
            int fid = AT(wf, i);
            if (fid != -1 && AT(excess, fid) > 0.0) {
                AT(excess, fid) -= AT(prod, i);
                AT(lab, fid) -= AT(prod, i);
                AT(wf, i) = -1;
                AT(wrw, i) = std::max(10.0, AT(wrw, i) * 0.9);
            }
        }
        uidx.clear();
        for (int i = 0; i < W; ++i) {
            if (AT(wf, i) == -1) uidx.push_back(i);
        }
        const int nu = static_cast<int>(uidx.size());
        for (int fid = 0; fid < F; ++fid) {
            double needed = AT(des, fid) - AT(lab, fid);
            if (needed > 0.0) {
                double offered = AT(off, fid);
                int hired = 0;
                if constexpr (RANGE) {
                    for (int i : uidx) {
                        if (AT(wf, i) == -1 && offered >= AT(wrw, i)) {
                            AT(wf, i) = fid;
                            AT(lab, fid) += AT(prod, i);
                            needed -= AT(prod, i);
                            ++hired;
                            AT(wrw, i) = offered * 1.05;
                            if (needed <= 0.0 || hired >= 10) break;
                        }
                    }
                } else {
                    for (int k = 0; k < nu; ++k) {
                        int i = AT(uidx, k);
                        if (AT(wf, i) == -1 && offered >= AT(wrw, i)) {
                            AT(wf, i) = fid;
                            AT(lab, fid) += AT(prod, i);
                            needed -= AT(prod, i);
                            ++hired;
                            AT(wrw, i) = offered * 1.05;
                            if (needed <= 0.0 || hired >= 10) break;
                        }
                    }
                }
            }
        }
        if constexpr (RANGE) {
            for (int i : uidx) {
                if (AT(wf, i) == -1) AT(wrw, i) = std::max(10.0, AT(wrw, i) * 0.98);
            }
        } else {
            for (int k = 0; k < nu; ++k) {
                int i = AT(uidx, k);
                if (AT(wf, i) == -1) AT(wrw, i) = std::max(10.0, AT(wrw, i) * 0.98);
            }
        }
        record(p, lab, W, step, m);
    }
}

int main(int argc, char** argv) {
    if (argc != 6) {
        std::fprintf(stderr, "usage: %s <baseline|index|range> <init_file> <steps> <reps> <warmups>\n", argv[0]);
        return 2;
    }
    const std::string variant = argv[1];
    const Population init = read_population(argv[2]);
    const int steps = std::stoi(argv[3]), reps = std::stoi(argv[4]), warmups = std::stoi(argv[5]);
    for (int r = -warmups; r < reps; ++r) {
        Population p = init;   // fresh copy, outside the timed region
        Metrics m{std::vector<double>(steps), std::vector<double>(steps), std::vector<double>(steps)};
        auto t0 = std::chrono::high_resolution_clock::now();
        if (variant == "baseline") simulate_baseline(p, steps, m);
        else if (variant == "index") simulate_opt<false>(p, steps, m);
        else if (variant == "range") simulate_opt<true>(p, steps, m);
        else { std::fprintf(stderr, "unknown variant %s\n", variant.c_str()); return 2; }
        auto t1 = std::chrono::high_resolution_clock::now();
        double secs = std::chrono::duration<double>(t1 - t0).count();
        if (r >= 0)
            std::printf("%d,%.9f,%.17g,%.17g,%.17g\n", r + 1, secs,
                        m.unemp[steps - 1], m.active[steps - 1], m.avgrw[steps - 1]);
    }
    return 0;
}
