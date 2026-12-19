# Lúmina Studio

**[Abrir o salão de demonstração](https://arthurfred-dev.github.io/lumina-studio/)** · [Contrato da API](server/README.md) · [Testes e pacote Java](https://github.com/ArthurFred-DEV/lumina-studio/actions)

Quando duas pessoas tentam reservar o mesmo horário, qual atendimento entra na agenda? Quando o preço de um corte muda, o que acontece com a receita do mês passado? O Lúmina Studio é um MVP de SaaS para pequenos salões que trata esses dois problemas na agenda e no financeiro.

> **English** · Multi-tenant salon scheduling with a Dart web client, Java 21, Spring Boot and H2. Each salon has an isolated owner account. Transactional scheduling prevents double bookings and preserves historical service prices. The public demo uses fictional data stored in the browser. Build the single JAR below to run the full application.

[![Agenda do salão com três profissionais, horários e atendimentos](docs/agenda.png)](https://arthurfred-dev.github.io/lumina-studio/)

## Testar a demonstração

A versão do GitHub Pages usa somente o armazenamento local do navegador. Use dados fictícios. O botão **Restaurar exemplo** substitui suas alterações pelos dados de demonstração.

1. Em **Agenda**, abra uma nova reserva para Lia Mendes às 08:30 de hoje. O sistema sinaliza o conflito. Troque para 18:00 e escolha um serviço de uma hora.
2. Salve, abra a reserva e marque o atendimento como concluído. Confira a receita realizada em **Financeiro**.
3. Em **Serviços**, altere o preço. O valor do atendimento concluído permanece igual. Novas reservas usam o novo preço.
4. Abra um cadastro em **Clientes** e expanda o histórico. É possível navegar de volta a uma reserva específica.
5. Em **Financeiro**, compare o realizado com o agendado e exporte o mês em CSV. A tabela inclui serviços e profissionais e omite nomes e telefones de clientes.

A agenda funciona das 08:00 às 20:00 em intervalos de 15 minutos. Escolha um dia, filtre por profissional ou clique em um espaço vazio para iniciar um agendamento. Em telas pequenas, deslize a agenda horizontalmente para ver mais profissionais.

## Executar a versão completa

Com **Java 21 ou posterior**, obtenha o artefato `lumina-studio` de uma [execução concluída](https://github.com/ArthurFred-DEV/lumina-studio/actions) e extraia o arquivo. Em uma pasta com permissão de escrita, execute

```sh
java -jar lumina-server.jar
```

Abra [127.0.0.1:8080](http://127.0.0.1:8080/) e clique em **Cadastrar meu salão**. O responsável entra na equipe automaticamente. Registre um serviço e um cliente para iniciar a agenda. Cada nova conta cria um salão independente. O primeiro acesso utiliza um banco vazio.

O JAR inclui a interface compilada. O H2 cria os arquivos em `./data` no diretório de execução. Use o mesmo diretório nas execuções seguintes para reencontrar seus dados. Para mudar o caminho, a porta ou outras configurações, consulte o [guia da API](server/README.md).

## Compilar a partir do código

Com Dart 3.14.4, JDK 21 e Maven 3.9 ou posterior, execute na raiz do repositório

```sh
dart pub get --enforce-lockfile
dart analyze
dart test
dart run tool/build.dart
mvn -B -f server/pom.xml verify
java -jar server/target/lumina-server.jar
```

Para gerar separadamente o exemplo estático em `build-demo/`, execute `dart run tool/build.dart --demo`. O GitHub Actions testa as duas linguagens, empacota o aplicativo completo e publica apenas a demonstração no Pages.

## Arquitetura e decisões

| Parte | Funcionamento |
| --- | --- |
| [Interface em Dart](lib/views.dart) | Agenda por profissional, formulários, histórico de clientes e painel mensal. |
| [Acesso a dados](lib/store.dart) | Uma opção de compilação seleciona a API da mesma origem ou o modo local. A aplicação conectada não salva credenciais no armazenamento do navegador. |
| [API Spring Boot](server/src/main/java/app/lumina) | Uma sessão associa o responsável ao salão. As consultas e gravações usam o identificador recuperado no servidor. |
| [Agenda transacional](server/src/main/java/app/lumina/SalonStore.java) | As gravações são serializadas por salão. Os horários ocupados são verificados na mesma transação em que a reserva é salva. |
| [Relatório financeiro](lib/metrics.dart) | Valores em centavos, ticket médio, receita por profissional e serviço e exportação mensal. A receita realizada usa atendimentos concluídos e representa o valor dos serviços, sem conciliação de pagamentos. |

O cliente sinaliza conflitos antes do envio. A API verifica a disponibilidade novamente quando grava. Cancelar libera a vaga sem apagar o histórico. O preço e a duração ficam na reserva e só são recalculados quando o usuário troca o serviço da reserva.

## Escopo atual

A versão conectada usa uma instância de servidor, um arquivo H2 e uma conta de gestão por salão. Profissionais são registros da agenda. A operação comercial ainda exige hospedagem, HTTPS, backups, monitoramento, controles de acesso e recuperação de contas. Cobrança de assinaturas, pagamentos e lembretes externos ficam fora desta versão.

As fontes DM Sans e Cormorant Garamond são distribuídas com suas licenças em [web/fonts](web/fonts).
