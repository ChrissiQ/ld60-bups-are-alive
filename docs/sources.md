# Sources

The published work the simulation and the encyclopedia take facts from. Each entry is looked up once and kept here, so a fact can be checked again without searching for it.

## Citing

- An entry's key is its first author's surname and the year, with a letter after the year when one author has two entries in a year (`Basan2015`, `Basan2020`; `Smith2019a`, `Smith2019b`).
- Code comments and the comments in `text/strings.cfg` cite an entry as `@Key`: `[search: @Biselli2020]`, or in prose, "(@Schink2019; @Biselli2020)". Several facts from one entry cite the same key.
- Text the player reads (the encyclopedia) names a source the way a reader expects ("Biselli, Schink and Gerland 2020"), and the comment above its key in `text/strings.cfg` cites the entry by its key.
- A new fact from the literature gets an entry here in the same change, with the paper's DOI (or a stable link where it has none) and the facts taken from it. An entry is written from the source itself, never from recall: no author list, volume or locator typed from memory (write "et al." or leave it out). When the figure, table or page a number comes from was checked, the entry says so.
- `tests/sources_test.gd` fails on a cited key with no entry and on an entry nothing cites.

The provenance tags beside a figure say where it comes from: `[search]` from a source (cited by its key), `[derived]` worked out from the code's rules and constants, `[measured]` read from a run, `[choice]` a game decision, `[placeholder]` not yet set with care, `[memory]` recalled and not checked against a source (treat it as unverified).

Not every sourced fact in the code is cited this way yet: some still name their source in prose ("Berg & Brown 1972") or carry `[memory]`. Converting one means adding its entry here and citing the key.

## Entries

### AlMamun2021

Al Mamun AAM, Kishida K, Christie PJ. Protein transfer through an F plasmid-encoded type IV secretion system suppresses the mating-induced SOS response. *mBio* 12(4): e01629-21 (2021). [doi:10.1128/mbio.01629-21](https://doi.org/10.1128/mbio.01629-21)

- Used for: that an F-like plasmid encodes the pilus and the transfer machinery (the encyclopedia's F factor entry).
- Checked (full text): "had no detectable effects on production of the pED208 F pilus" (Results). The work is on pED208, an F-like plasmid, not the F factor itself.

### Barker2004

Barker CS, Prüß BM, Matsumura P. Increased motility of *Escherichia coli* by insertion sequence element integration into the regulatory region of the *flhD* operon. *Journal of Bacteriology* 186(22): 7529–7537 (2004). [doi:10.1128/jb.186.22.7529-7537.2004](https://doi.org/10.1128/jb.186.22.7529-7537.2004)

- Used for: one insertion upstream of *flhD* that made swarming much faster (`Genome`, raised ceilings).
- Checked (abstract): "Purified motile derivatives contained an IS5 element insertion upstream of the flhD promoter, and swarm rates were sevenfold higher than that of the original isolate." The comparison is with the poorly motile original isolate.

### Basan2015

Basan M, Hui S, Okano H, Zhang Z, Shen Y, Williamson JR, Hwa T. Overflow metabolism in *Escherichia coli* results from efficient proteome allocation. *Nature* 528(7580): 99–104 (2015). [doi:10.1038/nature15765](https://doi.org/10.1038/nature15765)

- Used for: acetate overflow rising linearly with the growth rate above a threshold (`Biology` overflow section; the encyclopedia's acetate entry).
- Checked (full text): "Strikingly, the excretion of these fermentation products occurs widely even in the presence of oxygen in fast-growing bacteria and fungi" (Introduction); "the rate of acetate excretion per biomass, Jac, exhibits a simple, threshold-linear dependence on growth rate" (Results).

### Basan2020

Basan M, et al. A universal trade-off between growth and lag in fluctuating environments. *Nature* 584(7821): 470–474 (2020). [doi:10.1038/s41586-020-2505-4](https://doi.org/10.1038/s41586-020-2505-4)

- Used for: growth on acetate alone against growth on glucose (`Biology.ACETATE_UPTAKE`, `Genome.KEY_FACTOR`).

### Berg1972

Berg HC, Brown DA. Chemotaxis in *Escherichia coli* analysed by three-dimensional tracking. *Nature* 239(5374): 500–504 (1972). [doi:10.1038/239500a0](https://doi.org/10.1038/239500a0)

- Used for: chemotaxis toward a nutrient by suppressing spontaneous changes of direction (`Bup`, the chemotaxis description).
- Checked (abstract): "Chemotaxis toward amino-acids results from the suppression of directional changes which occur spontaneously in isotropic solutions." The abstract does not say the cell senses a concentration, and gives no run speed; Taute et al. 2015 quotes 14 µm/s from it.

### Biselli2020

Biselli E, Schink SJ, Gerland U. Slower growth of *Escherichia coli* leads to longer survival in carbon starvation due to a decrease in the maintenance rate. *Molecular Systems Biology* 16(6): e9478 (2020). [doi:10.15252/msb.20209478](https://doi.org/10.15252/msb.20209478)

- Used for: the death rate of starving cells and its growth with the growth rate before starvation, the maintenance of a starving cell, the share of a dead cell the living recover (`Biology.STARVE_MAINTENANCE`, `STARVE_DEATH_RATE`, `STARVE_DEATH_GROWTH_HOURS`, `DEATH_RELEASE`, `DEATH_PER_SECOND`; the encyclopedia's starvation, nutrient, husks and size entries).
- Checked (abstract): the death rate depends on the earlier conditions only through the growth rate, slower growth giving exponentially slower death, through a lower maintenance rate per cell volume. It calls the recycling yield constant; the full text has it rise with the growth rate (below).
- Checked (full text): "Cell volume during growth, in particular, increases exponentially with growth rate (Schaechter et al, 1958)" (Results; Schaechter 1958 was not read); "as shown in Schink et al (2019), cell widths do not change from steady‐state growth to starvation, while lengths decrease" (Figure 3 legend); "It ranges from 12% for the slowest growth to 23% for the fastest growth" (Results, recycling yield, Table EV2); "recycling yield, which is defined as the fraction of nutrients that a viable cell can scavenge from a dead cell" (Results).

### Blattner1997

Blattner FR, Plunkett G, Bloch CA, Perna NT, Burland V, Riley M, Collado-Vides J, Glasner JD, Rode CK, Mayhew GF, Gregor J, Davis NW, Kirkpatrick HA, Goeden MA, Rose DJ, Mau B, Shao Y. The complete genome sequence of *Escherichia coli* K-12. *Science* 277(5331): 1453–1462 (1997). [doi:10.1126/science.277.5331.1453](https://doi.org/10.1126/science.277.5331.1453)

- Used for: the number of genes in the chromosome (the encyclopedia's chromosome entry).
- Checked (abstract): "Of 4288 protein-coding genes annotated, 38 percent have no attributed function."

### Block1983

Block SM, Segall JE, Berg HC. Adaptation kinetics in bacterial chemotaxis. *Journal of Bacteriology* 154(1): 312–323 (1983). [doi:10.1128/jb.154.1.312-323.1983](https://doi.org/10.1128/jb.154.1.312-323.1983)

- Used for: how the tumble intervals respond to a change in attractant (`Biology.TUMBLE_UP_FACTOR`, whose tag keeps it unverified for ramps).
- Checked (full text, the authors' copy at https://authors.library.caltech.edu/2223/1/BLOjbact83.pdf): "both CCW and CW intervals became progressively longer, increasing as much as threefold (Fig. 3A)" (Results; a step of a-methyl-DL-aspartate, not a ramp). Abstract: "The change in bias increased with ramp rate, i.e., with the time rate of change of chemoreceptor occupancy." The text gives no tumble-rate factor for ramps.

### Blount2008

Blount ZD, Borland CZ, Lenski RE. Historical contingency and the evolution of a key innovation in an experimental population of *Escherichia coli*. *Proceedings of the National Academy of Sciences* 105(23): 7899–7906 (2008). [doi:10.1073/pnas.0803151105](https://doi.org/10.1073/pnas.0803151105)

- Used for: the rate at which a potentiated line makes the acetate key and the bound before potentiation (`Genome.KEY_RATE`, `KEY_POTENTIATION_RATE`; the encyclopedia's acetate key entry).
- Checked (full text, https://pmc.ncbi.nlm.nih.gov/articles/PMC2430337/): "Cit + mutants arose in 2 of the 280 new cultures, giving an estimate of 6.6 × 10 −13 for the mutation rate, with the 95% CI extending from 7.9 × 10 −14 to 2.4 × 10 −12" (Results); "the upper bound on the ancestral mutation rate to Cit + is 3.6 × 10 −13 per cell per generation" (Results); "one population eventually evolved the Cit + function, whereas all of the others remain Cit − after more than 40,000 generations" (Results). The paper leaves open whether the potentiating mutation was beneficial: "We also want to test whether the potentiating mutation was itself beneficial or, alternatively, a neutral or deleterious change that fortuitously hitchhiked to high frequency." (Discussion)

### Boe2000

Boe L, Danielsen M, Knudsen S, Petersen JB, Maymann J, Jensen PR. The frequency of mutators in populations of *Escherichia coli*. *Mutation Research* 448(1): 47–55 (2000). [doi:10.1016/s0027-5107(99)00239-0](https://doi.org/10.1016/s0027-5107(99)00239-0)

- Used for: the rate at which a mutator arises per cell per generation (`Genome.MUTATOR_RATE`).
- Checked (abstract): "this corresponds to a mutation rate from non-mutators to mutators of 5x10(-6) per bacterium per generation".

### Campos2014

Campos M, Surovtsev IV, Kato S, Paintdakhi A, Beltran B, Ebmeier SE, Jacobs-Wagner C. A constant size extension drives bacterial cell size homeostasis. *Cell* 159(6): 1433–1446 (2014). [doi:10.1016/j.cell.2014.11.022](https://doi.org/10.1016/j.cell.2014.11.022)

- Used for: division after adding a fixed amount of growth since birth, the adder (`Bup` header; the encyclopedia's mass entry).
- Checked (abstract): "growing, on average, the same amount between divisions, irrespective of cell length at birth". The abstract uses single-cell microscopy and does not use the word "adder". Its exponential growth in length was not reached.

### CarreonRodriguez2023

Carreón-Rodríguez OE, Gosset G, Escalante A, Bolívar F. Glucose transport in *Escherichia coli*: from basics to transport engineering. *Microorganisms* 11(6): 1588 (2023). [doi:10.3390/microorganisms11061588](https://doi.org/10.3390/microorganisms11061588)

- Used for: the half-saturation concentration of glucose uptake, in micromolar (`Bup.HALF_SATURATION`).
- Checked (full text, a review; the primary papers it cites were not read): "K m of EIIB Glc = 10–20 μM depending on the analyzed strain and growth conditions" (section on the PTS). Of its high-affinity systems it says "When growing at limiting micromolar glucose concentrations (hunger response)". The review gives no millimolar concentration a culture grows in, so that comparison is not checked here.

### Clark2005

Clark DA, Grant LC. The bacterial chemotactic response reflects a compromise between transient and steady-state behavior. *Proceedings of the National Academy of Sciences* 102(26): 9150–9155 (2005). [doi:10.1073/pnas.0407659102](https://doi.org/10.1073/pnas.0407659102)

- Used for: the trade-off between transient and steady-state performance of the chemotactic response (`Biology`, the response's memory).
- Checked (abstract): "Surprisingly, these two criteria conflict, so that when one performance criterion is most favorable, the other is unfavorable." The trade-off the paper finds is between short-run climbing and long-run aggregation; the abstract does not give the lobe timing that the code argues from it.

### Colin2021

Colin R, Ni B, Laganenka L, Sourjik V. Multiple functions of flagellar motility and chemotaxis in bacterial physiology. *FEMS Microbiology Reviews* 45(6): fuab038 (2021). [doi:10.1093/femsre/fuab038](https://doi.org/10.1093/femsre/fuab038)

- Used for: the tumbling of a bacterium that changes with conditions (the encyclopedia's sense entry).
- Checked (full text, a review; it cites Berg and Brown 1972 for this): "making them longer or shorter, if conditions get better or worse, respectively".

### Cooper2007

Cooper TF. Recombination speeds adaptation by reducing competition between beneficial mutations in populations of *Escherichia coli*. *PLoS Biology* 5(9): e225 (2007). [doi:10.1371/journal.pbio.0050225](https://doi.org/10.1371/journal.pbio.0050225)

- Used for: the rate of chromosomal gene transfer in a laboratory culture whose cells carry the F plasmid (`Genome`, the conjugation rate).
- Checked (full text): "This calculation gives an estimate of chromosomal gene transfer between rec+ cells of ∼1 × 10 −4 genes/cell/generation in the evolution environment." (Results, Recombination assays). The paper does not give the ratio of this rate to the mutation rate.

### Couturier2023

Couturier A, Virolle C, Goldlust K, Berne-Dedieu A, Reuter A, Nolivos S, Yamaichi Y, Bigot S, Lesterlin C. Real-time visualisation of the intracellular dynamics of conjugative plasmid transfer. *Nature Communications* 14: 294 (2023). [doi:10.1038/s41467-023-35978-3](https://doi.org/10.1038/s41467-023-35978-3)

- Used for: the speed of plasmid transfer (`Genome.CONJ_RATE`; the encyclopedia's F factor entry).
- Checked (full text): "Assuming the 2.9 ± 1.1 min lifespan of the Ssb-Ypet foci in transconjugants reflects the time required to complete the internalisation of the 108,000 nt ssDNA F plasmid, we calculated a 620 ± 164 nt s −1 transfer rate." (Results). The three minutes and the 620 nucleotides a second are the paper's estimate from a focus's lifespan, not a direct timing of the whole transfer.

### Drake1991

Drake JW. A constant rate of spontaneous mutation in DNA-based microbes. *Proceedings of the National Academy of Sciences* 88(16): 7160–7164 (1991). [doi:10.1073/pnas.88.16.7160](https://doi.org/10.1073/pnas.88.16.7160)

- Used for: the mutations per genome per division, as a mean over several microbes (`Biology.REAL_MUTATIONS_PER_DIVISION`; `Genome`, the rates and the mutator rate).
- Checked (abstract): "their mutation rates per genome vary by only approximately 2.5-fold, apparently randomly, around a mean value of 0.0033 per DNA replication". The mean is over several microbes (bacteriophages, a bacterium, a yeast, a fungus); the paper's *E. coli* entry was not read.

### Dvoriashyna2021

Dvoriashyna M, Lauga E. Hydrodynamics and direction change of tumbling bacteria. *PLOS ONE* 16(7): e0254551 (2021). [doi:10.1371/journal.pone.0254551](https://doi.org/10.1371/journal.pone.0254551)

- Used for: the spread of the earlier turning angles of a tumble (`Biology.TUMBLE_TURN_SPREAD`).
- Checked (full text, Table 2): "Berg and Brown [ 38 ] 68 ± 36". The caption does not define ±. Thirty-six degrees is 0.63 rad.

### Enjalbert2017

Enjalbert B, Millard P, Dinclaux M, Portais JC, Létisse F. Acetate fluxes in *Escherichia coli* are determined by the thermodynamic control of the Pta-AckA pathway. *Scientific Reports* 7: 42135 (2017). [doi:10.1038/srep42135](https://doi.org/10.1038/srep42135)

- Used for: acetate not slowing growth at the concentrations a dish reaches (`Biology` overflow section).

### Felsenstein1974

Felsenstein J. The evolutionary advantage of recombination. *Genetics* 78(2): 737–756 (1974). [doi:10.1093/genetics/78.2.737](https://doi.org/10.1093/genetics/78.2.737)

- Used for: harm building up in a lineage without recombination, Muller's ratchet (`Genome`, the header; the encyclopedia's harm entry).
- Checked (abstract): "It also predicts the "ratchet mechanism" discovered by Muller, who pointed out that deleterious mutants would more readily increase in a population without recombination."

### Foster2015

Foster PL, Lee H, Popodi E, Townes JP, Tang H. Determinants of spontaneous mutation in the bacterium *Escherichia coli* as revealed by whole-genome sequencing. *Proceedings of the National Academy of Sciences* 112(44): E5990–E5999 (2015). [doi:10.1073/pnas.1512136112](https://doi.org/10.1073/pnas.1512136112)

- Used for: the mutation-rate folds of the mutY and mutT mutators (`Genome`, the mutators comment; the encyclopedia's mutator entry).
- Checked (full text, Table 1, https://pmc.ncbi.nlm.nih.gov/articles/PMC4640725/): the mutY strain's rate relative to the wild type is 11 ("PFM6 mutY 485 24 1,972 10.2 1.2 22.1 2.6 11"); the mutT strain's is 156 ("PFM61 mutT 2234 25 599 149 9 321 19 156"). The abstract gives no fold figure for mutY or mutT.

### Fraebel2017

Fraebel DT, Mickalide H, Schnitkey D, Merritt J, Kuhlman TE, Kuehn S. Environment determines evolutionary trajectory in a constrained phenotypic space. *eLife* 6: e24669 (2017). [doi:10.7554/eLife.24669](https://doi.org/10.7554/eLife.24669)

- Used for: why goal 2 is not set in soft agar ([ADR 0003](adr/0003-goal-2-selects-sense-with-short-lived-plankton-clouds.md)); the run and tumble durations and the run speed (`Biology.SWIM_SPEED`, `RUN_SECONDS`, `TUMBLE_SECONDS`; the encyclopedia's speed entry), and the raised-ceiling figures (`Genome`, raised ceilings; `Genome.REACH_COST`).
- Checked (abstract and full text): *E. coli* selected for faster migration through low-viscosity (0.3%) agar, by repeatedly taking cells from the migrating front, evolves along a trade-off between swimming speed and growth rate; run speed and growth rate have the largest effect on the migration rate, tumble frequency only a small one.
- Checked (full text, Introduction and Results): "Motility in E. coli consists of runs, segments of nearly straight swimming ∼0.5 to 1 s long at ∼20 μm s-1, and tumbles that rapidly reorient the cell over a period of ∼0.1 s" (Introduction); the paper's own strain ran at 18.6 ± 6.4 μm s−1 (Results). "We also found that clpX E185* resulted in a statistically significant increase in run speed relative to founder (24.2 μm s −1 compared to 18.7 μm s −1 , p< 10 -10 )" (Results); the 28.7 µm/s ("for round 15: 28.7 ± 6.8 μm s −1") is the mean of the whole round-15 population in rich medium, not of the clpX mutant. "We observed a decline of about 10% in the maximum growth rate with selection in rich medium" and "In rich medium we observed a nearly 50% increase in the run speed ( | v r | ) between founder and rounds 10 to 15." (Results, Figure 3); both are rich-medium figures.

### Glover2022

Glover G, Voliotis M, Łapińska U, Invergo BM, Soanes D, O'Neill P, Moore K, Nikolic N, Petrov PG, Milner DS, Roy S, Heesom K, Richards TA, Tsaneva-Atanasova K, Pagliara S. Nutrient and salt depletion synergistically boosts glucose metabolism in individual *Escherichia coli* cells. *Communications Biology* 5: 385 (2022). [doi:10.1038/s42003-022-03336-6](https://doi.org/10.1038/s42003-022-03336-6)

- Used for: the prevailing view that glucose uptake increases with a cell's surface area, and the finding that increasing cell size does not accelerate glucose metabolism in single cells (`Bup.UPTAKE_PER_MASS`).
- Checked (abstract, introduction, results and discussion; the reference list and the proteomics and statistics at the end were not read): "Seminal experiments carried out in chemostats suggest that glucose uptake increases with cell surface area"; the changes in glucose accumulation "are not dictated by changes in cell size"; "changes in cell size alone cannot account for the measured glucose accumulation traits". The uptake measured is that of the fluorescent glucose analogue 2-NBDG, in *E. coli* BW25113.

### Goldlust2023

Goldlust K, Ducret A, Halte M, Dedieu-Berne A, Erhardt M, Lesterlin C. The F pilus serves as a conduit for the DNA during conjugation between physically distant bacteria. *Proceedings of the National Academy of Sciences* 120(47): e2310842120 (2023). [doi:10.1073/pnas.2310842120](https://doi.org/10.1073/pnas.2310842120)

- Used for: the length of the F pilus, which sets how close the cells must be to transfer DNA (`Genome.CONTACT_UM`).
- Checked (preprint, read as bioRxiv [doi:10.1101/2023.06.21.545889](https://doi.org/10.1101/2023.06.21.545889), https://www.biorxiv.org/content/10.1101/2023.06.21.545889v1.full; the published version was not read): "Analysis of pili length distribution shows that most pili are smaller than 2 µm in length and rarely exceed 4 µm, with an average length of 1.05 ± 0.92 µm (n = 647)" (Results, Fig. 1E).

### Good2017

Good BH, McDonald MJ, Barrick JE, Lenski RE, Desai MM. The dynamics of molecular evolution over 60,000 generations. *Nature* 551(7678): 45–50 (2017). [doi:10.1038/nature24287](https://doi.org/10.1038/nature24287)

- Used for: adaptation that goes on over tens of thousands of generations (`Genome`, raised ceilings).
- Checked (abstract): "Although the rate of fitness gain declines over time, molecular evolution is characterized by signatures of rapid adaptation throughout the duration of the experiment".

### Grant2021

Grant NA, Abdel Magid A, Franklin J, Dufour Y, Lenski RE. Changes in cell size and shape during 50,000 generations of experimental evolution with *Escherichia coli*. *Journal of Bacteriology* 203(10): e00469-20 (2021). [doi:10.1128/JB.00469-20](https://doi.org/10.1128/JB.00469-20)

- Used for: the growth of cell volume over the long-term experiment (`Genome`, raised ceilings; the encyclopedia's size and raised ceilings entries).
- Checked (full text, https://pmc.ncbi.nlm.nih.gov/articles/PMC8088598/): "On balance, the median cell volumes of the evolved clones were, on average, 1.49, 1.68, and 2.55 times greater than that of the ancestor at 2,000, 10,000, and 50,000 generations, respectively" (Results); "The average rate of cell volume increase was ∼0.17 fl per thousand generations in the first 2,000 generations but dropped to ∼0.02 and ∼0.007 fl per thousand generations in the following 8,000- and 40,000-generation intervals, respectively" (Results). The shrinking is in the rate per generation; the ratios to the ancestor do not shrink in the same way.

### Imhof2001

Imhof M, Schlötterer C. Fitness effects of advantageous mutations in evolving *Escherichia coli* populations. *Proceedings of the National Academy of Sciences* 98(3): 1113–1117 (2001). [doi:10.1073/pnas.98.3.1113](https://doi.org/10.1073/pnas.98.3.1113)

- Used for: the mean selection coefficient of beneficial mutations, 2%, and their exponential spread (`Genome`, the raise per division).
- Checked (abstract): "Consistent with an exponential distribution of the fitness effects, we observed a large fraction of advantageous mutations with a small effect and only few with large effect. The mean selection coefficient of advantageous mutations in our experiment was 0.02." The abstract's rate of beneficial mutations is "4 x 10(-9) per cell and generation", not the rate Perfeito et al. 2007 gives.

### Kalinin2009

Kalinin YV, Jiang L, Tu Y, Wu M. Logarithmic sensing in *Escherichia coli* bacterial chemotaxis. *Biophysical Journal* 96(6): 2439–2448 (2009). [doi:10.1016/j.bpj.2008.10.027](https://doi.org/10.1016/j.bpj.2008.10.027)

- Used for: the decay constant of the response to a logarithmic gradient, read from figure 6 (`Bup.CHEMOTAXIS_GAIN`).
- Checked (full text and figure 6, read by eye, about ±15%; the model comparison was not run): "We have found that μ is essentially a constant in the set of MeAsp concentrations shown in Fig. 6 , which is between 125–150 μ m 2 /s." (Results). Figure 6 caption: "The decay constant or v d / μ , from the exponential fits versus grad [L]/[L] near the peak chemotactic response region."

### Keegstra2026

Keegstra JM, Braissant O, Foffi R, Ushijima B, Müller O, Orphan VJ, Stocker R. Microcalorimetry reveals bacterial motility as an expensive trait during starvation. *bioRxiv* (2026), a preprint that no journal has reviewed. [doi:10.64898/2026.10.11.757999](https://doi.org/10.64898/2026.10.11.757999)

- Used for: the share of a starving bup's maintenance that is swimming (`Biology.STARVE_SWIM_SHARE`; the encyclopedia's starvation entry).
- Checked (abstract, https://sciety.org/articles/activity/10.64898/2026.10.11.757999): "The power dissipated for motility equals 35 % of total metabolism during starvation". That is *Vibrio coralliilyticus*, a marine bacterium. For *E. coli* the abstract gives the power, "0.70 µW/mL/OD when in motility buffer, comparable to marine bacteria despite the much lower swimming speed", and no share of its metabolism.

### Khan2011

Khan AI, Dinh DM, Schneider D, Lenski RE, Cooper TF. Negative epistasis between beneficial mutations in an evolving bacterial population. *Science* 332(6034): 1193–1196 (2011). [doi:10.1126/science.1203801](https://doi.org/10.1126/science.1203801)

- Used for: larger gains carrying more negative epistasis (`Genome`, raised ceilings).
- Checked (abstract; the first five fixed mutations of one population): "Epistasis depended on the effects of the combined mutations--the larger the expected benefit, the more negative the epistatic effect."

### Leatham2005

Leatham MP, Stevenson SJ, Gauger EJ, Krogfelt KA, Lins JJ, Haddock TL, Autieri SM, Conway T, Cohen PS. Mouse intestine selects nonmotile *flhDC* mutants of *Escherichia coli* MG1655 with increased colonizing ability and better utilization of carbon sources. *Infection and Immunity* 73(12): 8039–8049 (2005). [doi:10.1128/IAI.73.12.8039-8049.2005](https://doi.org/10.1128/IAI.73.12.8039-8049.2005)

- Used for: why goal 2 is not set in a gut ([ADR 0003](adr/0003-goal-2-selects-sense-with-short-lived-plankton-clouds.md)).
- Checked (abstract): the streptomycin-treated mouse large intestine selects nonmotile mutants with deletions in the *flhDC* operon, which grow 15 to 30% faster on the sugars tested and colonise better; Δ*flhDC* mutants made in the laboratory act the same.

### Lee2012

Lee H, Popodi E, Tang H, Foster PL. Rate and molecular spectrum of spontaneous mutations in the bacterium *Escherichia coli* as determined by whole-genome sequencing. *Proceedings of the National Academy of Sciences* 109(41): E2774–E2783 (2012). [doi:10.1073/pnas.1210309109](https://doi.org/10.1073/pnas.1210309109)

- Used for: the mutation rate of wild-type *E. coli* per genome per generation (`Biology.REAL_MUTATIONS_PER_DIVISION`; `Genome`, the rates and the mutator folds; the encyclopedia's mutator entry).
- Checked (full text, https://pmc.ncbi.nlm.nih.gov/articles/PMC3478608/): "the best estimate of the spontaneous mutation rate is the midpoint of these limits, 2.2 × 10 −10 mutations per nucleotide per generation or 1.0 × 10 −3 mutations per genome per generation ( Table 1 )" (Results). The paper calls this "about threefold lower than Drake's value of 3–4 × 10 −3 per genome per generation for all DNA-based microbes". For the mutL strain: "a 138-fold increase relative to the wild-type" (mutation accumulation). The mutS strain is not in this paper.

### Lee2016

Lee H, Doak TG, Popodi E, Foster PL, Tang H. Insertion sequence-caused large-scale rearrangements in the genome of *Escherichia coli*. *Nucleic Acids Research* 44(15): 7109–7119 (2016). [doi:10.1093/nar/gkw647](https://doi.org/10.1093/nar/gkw647)

- Used for: what a mutator does not raise in life, the jumps of mobile DNA (`Genome`, the mutators comment; the encyclopedia's mutator entry).
- Checked (abstract): "we estimate that the rate of IS insertion is 3.5 × 10(-4) insertions per genome per generation"; "transposition and deletion rates remain constant across the wild-type and 12 mutant E. coli lines", each deficient in a DNA repair pathway.

### Marshall2022

Marshall DJ, Malerba M, Lines T, Sezmis AL, Hasan CM, Lenski RE, McDonald MJ. Long-term experimental evolution decouples size and production costs in *Escherichia coli*. *Proceedings of the National Academy of Sciences* 119(21): e2200713119 (2022). [doi:10.1073/pnas.2200713119](https://doi.org/10.1073/pnas.2200713119)

- Used for: a measured scaling of whole-cell metabolism with cell volume within one species, kept as the counterpoint to the uptake law (`Bup.UPTAKE_PER_MASS`; the encyclopedia's size entry).
- Checked (title block, abstract and the start of the results): clones from the long-term evolution experiment, average volume from 0.239 fL for the ancestors to 0.670 fL at 60,000 generations; "The estimated scaling exponent for the metabolic rate, B, is 0.38, which differs significantly from interspecies comparisons". It compares evolved genotypes, not one cell as it grows, and the exponent is the metabolic rate against volume.
- Checked (abstract): "Over the course of their evolution, the cells have roughly doubled in size relative to their ancestors." (60,000 generations).

### Mattingly2021

Mattingly HH, Kamino K, Machta BB, Emonet T. *Escherichia coli* chemotaxis is information limited. *Nature Physics* 17(12): 1426–1431 (2021). [doi:10.1038/s41567-021-01380-3](https://doi.org/10.1038/s41567-021-01380-3)

- Used for: the chemotactic drift per unit gradient, χ (`Bup.CHEMOTAXIS_GAIN`).
- Checked (full text, https://pmc.ncbi.nlm.nih.gov/articles/PMC8758097/): "Population average drift speed increases linearly with gradient steepness v d = χ g ( χ = 4300 ± 150 μm 2 /s; blue line and shading; SI Section 22 )." (Figure 3B caption). "with length scales ranging from 10 mm ( g = 0.1 mm −1 ) to 2.5 mm ( g = 0.4 mm −1 )" (Results). The paper's gradients are 0.01–0.04 %/µm. The comparison with the code's model is not in the paper.

### Millard2023

Millard P, Gosselin-Monplaisir T, Uttenweiler-Joseph S, Enjalbert B. Acetate is a beneficial nutrient for *E. coli* at low glycolytic flux. *The EMBO Journal* 42(15): e113079 (2023). [doi:10.15252/embj.2022113079](https://doi.org/10.15252/embj.2022113079)

- Used for: acetate not slowing growth at the concentrations a dish reaches (`Biology` overflow section; the encyclopedia's acetate entry).
- Checked (abstract): "acetate makes E. coli more robust to glycolytic perturbations and is a valuable nutrient". It shows acetate is a nutrient that *E. coli* co-consumes with glucose; it does not measure one cell feeding another.

### Mora2010

Mora T, Wingreen NS. Limits of sensing temporal concentration changes by single cells. *Physical Review Letters* 104(24): 248101 (2010). [doi:10.1103/physrevlett.104.248101](https://doi.org/10.1103/physrevlett.104.248101)

- Used for: the noise of a sensed change, which falls as the number of molecules detected grows (`Bup`, the receptor noise).
- Checked (arXiv preprint 1002.3907 v1, https://arxiv.org/pdf/1002.3907; the published version was not read): "Sensing small numbers of molecules implies relative noise ∼n−1/2 , where n is the number of detected molecules." (Introduction). The paper has no receptor-count or receptor-array term.

### Nahku2010

Nahku R, Valgepea K, Lahtvee PJ, Erm S, Abner K, Adamberg K, Vilu R. Specific growth rate dependent transcriptome profiling of *Escherichia coli* K12 MG1655 in accelerostat cultures. *Journal of Biotechnology* 145(1): 60–65 (2010). [doi:10.1016/j.jbiotec.2009.10.007](https://doi.org/10.1016/j.jbiotec.2009.10.007)

- Used for: the growth rate at which acetate overflow begins (`Biology.ACETATE_THRESHOLD`).
- Checked (abstract): acetic acid accumulates from a growth rate of 0.34 ± 0.01 per hour.

### Ni2020

Ni B, Colin R, Link H, Endres RG, Sourjik V. Growth-rate dependent resource investment in bacterial motile behavior quantitatively follows potential benefit of chemotaxis. *Proceedings of the National Academy of Sciences* 117(1): 595–601 (2020). [doi:10.1073/pnas.1910849117](https://doi.org/10.1073/pnas.1910849117)

- Used for: the share of protein and energy that flagellar motility costs (`Biology.MOTILITY_SHARE`; `Genome.REACH_COST`, `KEY_COST`).
- Checked (full text, https://pmc.ncbi.nlm.nih.gov/articles/PMC6955288/): "Flagellar motility consumes several percent of total cellular protein and energy budget ( 9 , 10 ), which is primarily spent for the biogenesis of flagella and powering of their rotation" (Introduction); "the fitness cost of motility remained proportional to gene expression ( SI Appendix , Fig. S2 H )" (Results). The "several percent" is the paper's citation of a review and a database, which were not read; the SI figure was not read.

### Perfeito2007

Perfeito L, Fernandes L, Mota C, Gordo I. Adaptive mutations in bacteria: high rate and small effects. *Science* 317(5839): 813–815 (2007). [doi:10.1126/science.1142284](https://doi.org/10.1126/science.1142284)

- Used for: the rate of beneficial mutations per genome per generation (`Genome.REACH_RATE`).
- Checked (abstract): "We found a rate on the order of 10(-5) per genome per generation, which is 1000 times as high as previous estimates, and a mean selective advantage of 1%." The mean advantage here is 1%; the mean of 2% is Imhof et al.'s (see Imhof2001).

### Pfeiffer2001

Pfeiffer T, Schuster S, Bonhoeffer S. Cooperation and competition in the evolution of ATP-producing pathways. *Science* 292(5516): 504–507 (2001). [doi:10.1126/science.1058079](https://doi.org/10.1126/science.1058079)

- Used for: the trade-off between the rate and the yield of energy production (the encyclopedia's metabolism entry).
- Checked (abstract): "Heterotrophic organisms generally face a trade-off between rate and yield of adenosine triphosphate (ATP) production." The paper is about ATP production; it is the closest general trade-off found.

### Pinhal2019

Pinhal S, Ropers D, Geiselmann J, de Jong H. Acetate metabolism and the inhibition of bacterial growth by acetate. *Journal of Bacteriology* 201(13): e00147-19 (2019). [doi:10.1128/JB.00147-19](https://doi.org/10.1128/JB.00147-19)

- Used for: growth on acetate alone against growth on glucose, and the acetate concentrations that slow growth (`Biology.ACETATE_UPTAKE`, the overflow section; `Genome.KEY_FACTOR`).

### Rosenzweig1994

Rosenzweig RF, Sharp RR, Treves DS, Adams J. Microbial evolution in a simple unstructured environment: genetic differentiation in *Escherichia coli*. *Genetics* 137(4): 903–917 (1994). [doi:10.1093/genetics/137.4.903](https://doi.org/10.1093/genetics/137.4.903)

- Used for: regulatory mutations of acetyl-CoA synthetase that give acetate cross-feeding (`Genome`, the acetate key; the encyclopedia's acetate key entry).
- Checked (abstract): "Regulatory (constitutive and null) mutations in acetyl-coenzyme A synthetase accounted for different patterns of acetate secretion and uptake seen."

### Schink2019

Schink SJ, Biselli E, Ammar C, Gerland U. Death rate of *E. coli* during starvation is set by maintenance cost and biomass recycling. *Cell Systems* 9(1): 64–73 (2019). [doi:10.1016/j.cels.2019.06.003](https://doi.org/10.1016/j.cels.2019.06.003)

- Used for: starvation death as a constant rate set by maintenance and by what the living recover from the dead (`Biology` starvation section; the encyclopedia's starvation entry). Also the choice that a starving bup's death rate rises with its swimming upkeep (`Biology.STARVE_SWIM_SHARE`): the paper's relation is for a whole culture, and applying it to one bup's speed is the game's choice.

### Segall1986

Segall JE, Block SM, Berg HC. Temporal comparisons in bacterial chemotaxis. *Proceedings of the National Academy of Sciences* 83(23): 8987–8991 (1986). [doi:10.1073/pnas.83.23.8987](https://doi.org/10.1073/pnas.83.23.8987)

- Used for: the two lobes of the chemotactic response, a positive one for the past second and a negative one for the seconds before it (`Biology`, the response; the encyclopedia's sense entry).
- Checked (abstract): "the past second is given a positive weighting, the previous 3 sec are given a negative weighting, and the cells respond to the difference." The abstract's window of short-term comparisons is "4 sec into the past". The work is on tethered cells under stimuli; the abstract does not say the comparison is made during a straight run.

### Stocker2008

Stocker R, Seymour JR, Samadani A, Hunt DE, Polz MF. Rapid chemotactic response enables marine bacteria to exploit ephemeral microscale nutrient patches. *Proceedings of the National Academy of Sciences* 105(11): 4209–4214 (2008). [doi:10.1073/pnas.0709765105](https://doi.org/10.1073/pnas.0709765105)

- Used for: what sensing gains in short-lived nutrient patches, the reason goal 2 uses plankton clouds ([ADR 0003](adr/0003-goal-2-selects-sense-with-short-lived-plankton-clouds.md)); the starting width of a patch (`Plankton.PATCH_RADIUS`).
- Checked (abstract): in microfluidic nutrient pulses (as from lysed algae) the fastest 20% of chemotactic *Pseudoalteromonas haloplanktis* got 10 times the nutrient exposure of nonmotile cells, and in plumes behind sinking particles up to 4 times.
- Checked (full text): "Measurements of C ( x ) showed that the patch diffused from an original width of 300 μm to ≈1 mm within 3 min" (Results, Diffusing Nutrient Pulse); the patch was a microinjected pulse in a microchannel.

### Taute2015

Taute KM, Gude S, Tans SJ, Shimizu TS. High-throughput 3D tracking of bacteria on a standard phase contrast microscope. *Nature Communications* 6: 8776 (2015). [doi:10.1038/ncomms9776](https://doi.org/10.1038/ncomms9776)

- Used for: the run and tumble durations and the turning angle of a tumble (`Biology.RUN_SECONDS`, `TUMBLE_SECONDS`, `TUMBLE_TURN_MEAN`), for the strain and medium the paper used (*E. coli* AW405 in its own medium).
- Checked (full text, https://www.ebi.ac.uk/europepmc/webservices/rest/PMC4659942/fullTextXML): "We find approximately exponentially distributed run and tumble durations ( Fig. 4b ) with characteristic time scales 0.64 s and 0.19 s, respectively, that are similar to those observed previously" (Results); "For the turning angles, we find a population mean of 57°, smaller than the 68° previously reported 1" (Results; reference 1 is the 1972 paper).

### Tenaillon2016

Tenaillon O, Barrick JE, Ribeck N, Deatherage DE, Blanchard JL, Dasgupta A, Wu GC, Wielgoss S, Cruveiller S, Médigue C, Schneider D, Lenski RE. Tempo and mode of genome evolution in a 50,000-generation experiment. *Nature* 536(7615): 165–170 (2016). [doi:10.1038/nature18959](https://doi.org/10.1038/nature18959)

- Used for: the daily transfers, the freezing and the generation count of the long-term experiment (the encyclopedia's generation, population cap and freezer entries).
- Checked (full text, Methods, https://pmc.ncbi.nlm.nih.gov/articles/PMC4988878/): "by daily 100-fold dilutions in 10 mL Davis minimal medium with 25 μg/mL glucose" (Methods); "The regrowth allows ~6.67 generations per day" (Methods); "Whole-population samples are taken every 75th transfer (500 generations) and stored with glycerol as a cryoprotectant at –80°C" (Methods). The paper gives the count per day; it does not define a generation.

### Treves1998

Treves DS, Manning S, Adams J. Repeated evolution of an acetate-crossfeeding polymorphism in long-term populations of *Escherichia coli*. *Molecular Biology and Evolution* 15(7): 789–797 (1998). [doi:10.1093/oxfordjournals.molbev.a025984](https://doi.org/10.1093/oxfordjournals.molbev.a025984)

- Used for: the acs regulatory mutations that take up low acetate better (`Genome`, the acetate key and its factor; the encyclopedia's acetate key entry).
- Checked (abstract): "Mutations in the 5' regulatory region of the acetyl CoA synthetase locus are responsible for all the acetate crossfeeding phenotypes found." and the acetate-crossfeeding phenotype "allows for the enhanced uptake of low levels of exogenous acetate". The abstract gives no growth rates on acetate and on glucose, so a comparison of growth is not checked.

### Valgepea2010

Valgepea K, et al. Systems biology approach reveals that overflow metabolism of acetate in *Escherichia coli* is triggered by carbon catabolite repression of acetyl-CoA synthetase. *BMC Systems Biology* 4: 166 (2010). [doi:10.1186/1752-0509-4-166](https://doi.org/10.1186/1752-0509-4-166)

- Used for: the growth rate at which overflow begins, the share of glucose carbon let go as acetate, the yield per glucose not falling (`Biology.ACETATE_THRESHOLD`, `ACETATE_SLOPE`).
- Checked (abstract): overflow begins with the repression of acetyl-CoA synthetase at a growth rate of about 0.27 per hour.

### Vogwill2015

Vogwill T, MacLean RC. The genetic basis of the fitness costs of antimicrobial resistance: a meta-analysis approach. *Evolutionary Applications* 8(3): 284–295 (2015). [doi:10.1111/eva.12202](https://doi.org/10.1111/eva.12202)

- Used for: the fitness cost of carrying a plasmid that has a resistance gene, as the share of growth a donor gives up (`Genome.DONOR_COST`).
- Checked (full text, https://www.ebi.ac.uk/europepmc/webservices/rest/PMC4380922/fullTextXML): "The average cost of acquiring resistance via a plasmid (0.91 ± 0.024) is lower than the cost of resistance due to chromosomal mutations (0.79 ± 0.024)." (Results, Figure 4); "The bars are the means of 78 mechanisms of mutational resistance, 49 plasmids, and 7 other mobile genetic elements" (Figure 4 legend). The 0.91 is a fitness ratio. The 49 plasmids are resistance plasmids; the word "conjugative" does not occur in the text.

### Wielgoss2013

Wielgoss S, Barrick JE, Tenaillon O, Wiser MJ, Dittmar WJ, Cruveiller S, Chane-Woon-Ming B, Médigue C, Lenski RE, Schneider D. Mutation rate dynamics in a bacterial population reflect tension between adaptation and genetic load. *Proceedings of the National Academy of Sciences* 110(1): 222–227 (2013). [doi:10.1073/pnas.1219574110](https://doi.org/10.1073/pnas.1219574110)

- Used for: the mutT fold and the antimutator cut of the mutY mutations (`Genome`, the mutators comment and `MUTATOR_DOWN_SHARE`; the encyclopedia's mutator entry).
- Checked (abstract): "the mutT mutation increased the point-mutation rate by ∼150-fold"; "the mutY mutations reduced the rate by ∼40-60%, with a corresponding decrease in the genetic load". The mutY mutations arose in a lineage that had first evolved a mutT hypermutator. The abstract gives no mutS or mutL figure.

### Wiser2013

Wiser MJ, Ribeck N, Lenski RE. Long-term dynamics of adaptation in asexual populations. *Science* 342(6164): 1364–1367 (2013). [doi:10.1126/science.1243357](https://doi.org/10.1126/science.1243357)

- Used for: adaptation with no hard ceiling over tens of thousands of generations (`Genome`, raised ceilings; the encyclopedia's raised ceilings entry).
- Checked (abstract): "we examine fitness trajectories for 12 Escherichia coli populations during 50,000 generations. Mean fitness appears to increase without bound, consistent with a power law." The paper measures fitness, not growth rate or size.
