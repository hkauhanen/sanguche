require(ggplot2)
require(ggsci)


wals <- read.csv("../results/xval_wals.csv")
wals$dataset <- "WALS"

gram <- read.csv("../results/xval_grambank.csv")
gram$dataset <- "Grambank"

data <- rbind(wals, gram)
data$metric <- data$gravity_type

g <- ggplot(subset(data, cap == 100), aes(x=gravity_exponent, y=accuracy, color=metric, pch=metric)) + geom_point(alpha=0.5) + geom_smooth(se=FALSE, linewidth=0.5) + facet_wrap(.~dataset) + scale_color_npg() + ylim(0.60, 1.00) + xlab("gravity exponent") + ylab("out-of-sample prediction accuracy (max = 1)") + theme_bw()

pdf("../output/xval.pdf", height=6, width=7)
print(g)
dev.off()
