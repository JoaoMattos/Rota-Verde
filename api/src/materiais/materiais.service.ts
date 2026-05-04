import { Injectable } from '@nestjs/common';

@Injectable()
export class MateriaisService {
  private readonly tipos = [
    { value: 'plastico', label: 'Plástico' },
    { value: 'papel', label: 'Papel' },
    { value: 'papelao', label: 'Papelão' },
    { value: 'vidro', label: 'Vidro' },
    { value: 'metal', label: 'Metal' },
    { value: 'oleo', label: 'Óleo' },
    { value: 'eletronico', label: 'Eletrônico' },
    { value: 'organico', label: 'Orgânico' },
    { value: 'outro', label: 'Outro' },
  ];

  getTipos() {
    return { data: this.tipos };
  }
}
