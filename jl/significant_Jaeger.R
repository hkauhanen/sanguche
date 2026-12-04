# adapted from Gerhard Jäger's code at
# 
# https://codeberg.org/profgerhard/comparison_wals_grambank/src/branch/main/analysis.qmd
#
# MIT License



library(tidyverse)


logistic <- function(x) exp(x) / (1 + exp(x))

d <- read_csv("../tmp/gbwals_all_pairs.csv", show_col_types = FALSE)

# Cap Inf at a finite display value (NA/NNum GramBank and VS/VO WALS are Inf)
d_capped <- d |> mutate(lbf = ifelse(is.infinite(lbf) & lbf > 0, 55, lbf))

# Significance: Bayesian FDR < 5%
sig_status <- function(df) {
  df |>
    arrange(desc(lbf)) |>
    mutate(fdr = cumsum(logistic(-lbf)),
           significant = fdr < 0.05)
}

d_sig <- bind_rows(
  sig_status(filter(d_capped, dataset == "WALS")),
  sig_status(filter(d_capped, dataset == "GramBank"))
)

n_sig <- d_sig |> filter(significant) |> count(dataset)

# Wide format for scatter plots: one row per pair, columns lbf_W, lbf_G, rho_W, rho_G
wide <- d_capped |>
  select(feat1, feat2, dataset, lbf, rho_mean) |>
  pivot_wider(names_from = dataset, values_from = c(lbf, rho_mean)) |>
  rename(lbf_W = lbf_WALS, lbf_G = lbf_GramBank,
         rho_W = rho_mean_WALS, rho_G = rho_mean_GramBank)

#sig_w <- d_sig |> filter(dataset == "WALS",    significant) |> select(feat1, feat2)
#sig_g <- d_sig |> filter(dataset == "GramBank", significant) |> select(feat1, feat2)

sig <- d_sig |> select(dataset, significant, feat1, feat2)

sig$status <- ifelse(sig$significant, "interacting", "non-interacting")


write.csv(sig[, c("dataset", "status", "feat1", "feat2")], "../tmp/interacting.csv", row.names=FALSE)
