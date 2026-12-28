#!/bin/bash
set -o pipefail
cd "$1"
B=https://inaturalist-open-data.s3.amazonaws.com
# fish research-grade obs (all), plus 1/1500 random sample of non-fish research obs
curl -s --retry 5 $B/observations.csv.gz | gzip -dc | mawk -F'\t' 'BEGIN{while((getline l<"fish_taxa.tsv")>0){split(l,x,"\t");f[x[1]]=1};srand(7)} $7=="research"{if($6 in f)print>"obs_fish.tsv";else if(rand()<0.0006)print>"obs_neg.tsv"}'
echo "obs exit ${PIPESTATUS[*]}" 
wc -l obs_*.tsv
curl -s --retry 5 $B/photos.csv.gz | gzip -dc | mawk -F'\t' 'BEGIN{while((getline l<"obs_fish.tsv")>0){split(l,x,"\t");o[x[1]]=1};while((getline l<"obs_neg.tsv")>0){split(l,x,"\t");n[x[1]]=1}} $3 in o{print>"ph_fish.tsv"} $3 in n{print>"ph_neg.tsv"}'
echo "photos exit ${PIPESTATUS[*]}"
wc -l ph_*.tsv
