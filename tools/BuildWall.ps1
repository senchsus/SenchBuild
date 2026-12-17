# SenchBuild 0.5 | build VISE texture pages from the supplied 624x624 game reference
param([Parameter(Mandatory=$true)][string]$Source,[Parameter(Mandatory=$true)][string]$Scripts)
$ErrorActionPreference='Stop'
if ((Get-FileHash -LiteralPath $Source).Hash -ne 'C211AEDB2980F1888DCB5DECAE5FC0BC134E0B0231223C20FEF9AB4F2BEEAAAE') { throw 'Unexpected texture source' }
$dir=Join-Path $Scripts 'SenchWood'
if(Test-Path -LiteralPath $dir){throw 'SenchWood already exists'}
Add-Type -AssemblyName System.Drawing
$src=[Drawing.Bitmap]::new($Source)
try {
    if($src.Width -ne 624 -or $src.Height -ne 624){throw 'Expected 624x624'}
    [void][IO.Directory]::CreateDirectory($dir)
    # Map the photographed quadrilateral to local wall UVs, retaining original RGB.
    # Each tile is independently drawable with vise.ui.draw_image.
    $wall=[Drawing.Bitmap]::new(456,360)
    try {
        $visible=0
        for($y=0;$y -lt 360;$y++){
            $v=($y+0.5)/360
            for($x=0;$x -lt 456;$x++){
                $u=($x+0.5)/456
                $sx=[int][Math]::Floor(89+457*$u-22*$u*$v)
                $sy=[int][Math]::Floor(138-10*$u+(314+60*$u)*$v)
                $c=$src.GetPixel($sx,$sy)
                if([Math]::Abs($c.R-63)+[Math]::Abs($c.G-63)+[Math]::Abs($c.B-63) -le 6){continue}
                $wall.SetPixel($x,$y,$c)
                $visible++
            }
        }
        if($visible -lt 130000){throw 'Unexpected wall coverage'}
        for($row=0;$row -lt 6;$row++){
            for($col=0;$col -lt 12;$col++){
                $rect=[Drawing.Rectangle]::new(($col*38),($row*60),38,60)
                $tile=$wall.Clone($rect,$wall.PixelFormat)
                try {
                    $name=($row*12+$col).ToString()+'.png'
                    $tile.Save((Join-Path $dir $name),[Drawing.Imaging.ImageFormat]::Png)
                } finally {$tile.Dispose()}
            }
        }
        "Visible texels: $visible"
    } finally {$wall.Dispose()}
} finally {$src.Dispose()}
Get-ChildItem -LiteralPath $dir -File | Measure-Object -Property Length -Sum | Select-Object Count,Sum
