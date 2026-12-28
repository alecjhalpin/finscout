B=https://inaturalist-open-data.s3.amazonaws.com
curl -s --retry 5 $B/observations.csv.gz | gzip -dc | mawk -F'\t' 'BEGIN{OFS="\t";while((getline l<"fish_taxa.tsv")>0){split(l,x,"\t");f[x[1]]=1};srand(11)} $7=="research"{if($6 in f)print $1,$2,$3,$4,$6,$8>"obs_fish.tsv";else if(rand()<0.0008)print $1,$2,$3,$4,$6,$8>"obs_neg.tsv"} NR%50000000==0{print NR>"obs.prog";fflush()}'
echo "obs ${PIPESTATUS[*]}" > obs.done
