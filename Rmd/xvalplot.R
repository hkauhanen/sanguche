require(ggplot2)
require(ggsci)


xvalplot <- function(data) {
  data$metric <- data$gravity_type

  g <- ggplot(data, aes(x=gravity_exponent, y=accuracy, color=metric, pch=metric)) 
  g <- g + geom_point(alpha=0.5) 
  g <- g + geom_smooth(se=FALSE, linewidth=0.5) 
  g <- g + facet_wrap(.~dataset) 
  g <- g + scale_color_npg() 
  g <- g + ylim(0.60, 1.00) 
  g <- g + xlab("gravity exponent") 
  g <- g + ylab("out-of-sample prediction accuracy (max = 1)") 
  g <- g + theme_bw()

  g
}

