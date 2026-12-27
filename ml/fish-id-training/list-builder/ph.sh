B=https://inaturalist-open-data.s3.amazonaws.com
curl -s --retry 5 $B/photos.csv.gz | gzip -dc | mawk -F'\t' 'BEGIN{OFS="\t"} ($6=="CC0"||$6=="CC-BY"||$6=="PD")&&$9<6{print $3,$2,$4,$5,$6,$7,$8,$9} NR%50000000==0{print NR>"ph.prog";fflush("ph.prog")}' | gzip -1 > ph_open.tsv.gz
echo "ph ${PIPESTATUS[*]}" > ph.done
